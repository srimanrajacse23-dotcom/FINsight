"""Owner-only document images, separate from insurance policy attachments."""

import base64
import os

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from fastapi import APIRouter, Depends, HTTPException
from pydantic import Field
from sqlalchemy import func, select

from .auth import new_id
from .documents import reference_key, storage
from .ledger import zone
from .models import vault
from .planner import Profile
from .repository import Store, require
from .schemas import Input, Key, Name

router = APIRouter(prefix="/vault")
cipher = AESGCM(
    HKDF(
        algorithm=hashes.SHA256(), length=32, salt=None, info=b"FINsight/vault/v1"
    ).derive(reference_key.encode())
)


class Upload(Input):
    title: Name
    image: str = Field(min_length=1, max_length=2666668)


def seal(value, context):
    nonce = os.urandom(12)
    return nonce + cipher.encrypt(nonce, value, context.encode())


def unseal(value, context):
    try:
        return cipher.decrypt(value[:12], value[12:], context.encode())
    except (InvalidTag, ValueError):
        raise HTTPException(503, "Document unavailable")


def scope(s, profile):
    return (vault.c.uid == s.uid, vault.c.profile == profile)


@router.get("/{profile}")
def listing(profile: Profile, s: Store = Depends()):
    rows = s.db.execute(
        select(vault.c.id, vault.c.created, vault.c.label)
        .where(*scope(s, profile))
        .order_by(vault.c.created.desc())
    )
    return dict(
        items=[
            dict(
                id=row.id,
                title=unseal(row.label, f"{s.uid}/{profile}/{row.id}/label").decode(),
                day=row.created.astimezone(zone).date(),
            )
            for row in rows
        ]
    )


@router.post("/{profile}")
def upload(profile: Profile, body: Upload, s: Store = Depends()):
    count = s.db.scalar(
        select(func.count()).select_from(vault).where(*scope(s, profile))
    )
    require(count < 25, "This vault is full. Remove a document first.")
    try:
        raw = base64.b64decode(body.image, validate=True)
    except ValueError:
        raise HTTPException(422, "Invalid image")
    if len(raw) > 2000000:
        raise HTTPException(413, "Document too large")
    clean = storage.validate(
        raw, "image/png" if raw.startswith(b"\x89PNG") else "image/jpeg"
    )
    for row in s.db.execute(
        select(vault.c.id, vault.c.image).where(*scope(s, profile))
    ).yield_per(1):
        require(
            unseal(row.image, f"{s.uid}/{profile}/{row.id}/image") != clean,
            "This image is already saved in this profile",
        )
    key = new_id()
    context = f"{s.uid}/{profile}/{key}/"
    s.add(
        vault,
        id=key,
        profile=profile,
        label=seal(body.title.encode(), context + "label"),
        image=seal(clean, context + "image"),
    )
    return s.save(dict(id=key))


@router.get("/{profile}/{key}")
def view(profile: Profile, key: Key, s: Store = Depends()):
    image = s.db.scalar(
        select(vault.c.image).where(*scope(s, profile), vault.c.id == key)
    )
    if image is None:
        raise HTTPException(404, "Document not found")
    clean = unseal(image, f"{s.uid}/{profile}/{key}/image")
    return dict(image=base64.b64encode(clean).decode())


@router.delete("/{profile}/{key}")
def remove(profile: Profile, key: Key, s: Store = Depends()):
    if not s.db.execute(
        vault.delete().where(*scope(s, profile), vault.c.id == key)
    ).rowcount:
        raise HTTPException(404, "Document not found")
    from . import work
    from .models import profiles

    p = s.uid if profile == "personal" else profile
    prefs = work.preferences(s, p).copy()
    warranties = prefs.get("warranties", {}).copy()
    if warranties.pop(key, None):
        s.update(profiles, p, preferences=dict(prefs, warranties=warranties))
    return s.save(dict(removed=True))
