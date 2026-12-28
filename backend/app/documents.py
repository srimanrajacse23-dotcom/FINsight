import hmac
import io
import os

from fastapi import HTTPException, Response
from PIL import Image

from .auth import secret
from .models import documents, policies
from .repository import require

reference_key = os.environ["POLICY_SECRET"]
if len(reference_key) < 32 or reference_key == secret:
    raise RuntimeError("Set a distinct POLICY_SECRET")

limit = int(os.getenv("MAX_DOCUMENT_BYTES", "3145728"))


def policy_values(body):
    v = body.model_dump()
    require(
        body.start <= body.renewal <= body.expiry and body.start < body.expiry,
        "Invalid policy dates",
    )
    number = v.pop("number").strip().upper()
    require(len(number) >= 5, "Policy reference too short")
    return dict(
        **v,
        suffix=number[-4:],
        reference=hmac.digest(reference_key.encode(), number.encode(), "sha256").hex(),
    )


def public(row):
    return {k: v for k, v in row.items() if k != "reference"}


class PrivateDocuments:
    def validate(self, raw, mime):
        if len(raw) > limit:
            raise HTTPException(413, "Document too large")
        try:
            with Image.open(io.BytesIO(raw), formats=["PNG", "JPEG"]) as im:
                if (
                    im.width * im.height > 10000000
                    or im.n_frames != 1
                    or Image.MIME[im.format] != mime
                ):
                    raise ValueError()
                im.load()
                clean = io.BytesIO()
                with im.convert("RGB") as pixels:
                    pixels.info.clear()
                    pixels.save(clean, format=im.format)
                if clean.tell() > limit:
                    raise HTTPException(413, "Decoded file too large")
                return clean.getvalue()
        except (ValueError, OSError, Image.DecompressionBombError, SyntaxError):
            raise HTTPException(422, "Invalid PNG or JPEG")

    def put(self, s, key, raw, mime):
        s.active(policies, key)
        data = self.validate(raw, mime)
        old = s.rows(documents, documents.c.policy == key)
        if old:
            s.update(documents, old[0].id, mime=mime, content=data)
        else:
            s.add(documents, policy=key, mime=mime, content=data)
        return {"stored": True}

    def get(self, s, key):
        s.active(policies, key)
        rows = s.rows(documents, documents.c.policy == key)
        if not rows:
            raise HTTPException(404, "No document")
        doc = rows[0]
        suffix = "png" if doc.mime == "image/png" else "jpg"
        return Response(
            doc.content,
            media_type=doc.mime,
            headers={
                "Content-Disposition": f'attachment; filename="{doc.id}.{suffix}"'
            },
        )


storage = PrivateDocuments()
