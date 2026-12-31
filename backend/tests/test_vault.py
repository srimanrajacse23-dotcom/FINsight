import base64
import io

from PIL import Image, PngImagePlugin
from sqlalchemy import select
from test_api import client, login, ok, register

from app.database import engine
from app.models import vault


def test_vault_is_private_and_sanitised():
    c, other = client(), client()
    path = "vault/personal"
    assert c.get(path).status_code == 401
    login(c, register(c))
    login(other, register(other))
    image = io.BytesIO()
    info = PngImagePlugin.PngInfo()
    info.add_text("comment", "test metadata")
    Image.new("RGB", (8, 8), "green").save(
        image, "PNG", pnginfo=info, icc_profile=b"private marker"
    )
    body = dict(
        title="Sample document", image=base64.b64encode(image.getvalue()).decode()
    )
    assert c.post(path, json=dict(body, image="!!")).status_code == 422
    assert c.post(path, json=dict(body, image="SGk=")).status_code == 422
    assert c.post("vault/all", json=body).status_code == 422
    assert (
        c.post(
            path, json=body, headers={"origin": "https://foreign.invalid"}
        ).status_code
        == 403
    )
    key = ok(c.post(path, json=body))["id"]
    assert c.post(path, json=body).status_code == 409
    item = f"{path}/{key}"
    for actor, prefix in [(other, path), (c, "vault/business")]:
        assert not ok(actor.get(prefix))["items"]
        assert actor.get(f"{prefix}/{key}").status_code == 404
        assert actor.delete(f"{prefix}/{key}").status_code == 404
    (doc,) = ok(c.get(path))["items"]
    assert doc["title"] == body["title"] and "image" not in doc
    response = c.get(item)
    assert response.headers["cache-control"] == "no-store"
    data = base64.b64decode(ok(response)["image"])
    assert b"test metadata" not in data and Image.open(io.BytesIO(data)).size == (8, 8)
    assert "icc_profile" not in Image.open(io.BytesIO(data)).info
    with engine.begin() as db:
        row = db.execute(select(vault).where(vault.c.id == key)).one()
        assert body["title"].encode() not in row.label and data not in row.image
        db.execute(vault.update().where(vault.c.id == key).values(image=row.label))
    assert c.get(item).status_code == 503
    assert ok(c.delete(item))["removed"]
    assert c.get(item).status_code == 404
