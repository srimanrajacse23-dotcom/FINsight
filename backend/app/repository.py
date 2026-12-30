from fastapi import Depends, HTTPException
from sqlalchemy import select

from .auth import new_id, now
from .database import database
from .demo_scope import workspace


def require(condition, message="Invalid operation"):
    if not condition:
        raise HTTPException(409, message)


class Store:
    def __init__(self, user=Depends(workspace), db=Depends(database)):
        self.uid = user.id
        self.db = db

    def query(self, t):
        return select(t).where(t.c.uid == self.uid)

    def rows(self, t, *filters):
        return (
            self.db.execute(
                self.query(t).where(*filters).order_by(t.c.created.desc(), t.c.id)
            )
            .mappings()
            .all()
        )

    def one(self, t, key, optional=False):
        row = self.db.execute(self.query(t).where(t.c.id == key)).mappings().first()
        if not row and not optional:
            raise HTTPException(404, "Record not found")
        return row

    def active(self, t, key):
        row = self.one(t, key)
        require(row.status == "active", "Record is inactive")
        return row

    def add(self, t, **values):
        values.setdefault("id", new_id())
        return (
            self.db.execute(t.insert().values(uid=self.uid, **values).returning(t))
            .mappings()
            .one()
        )

    def update(self, t, key, **values):
        return (
            self.db.execute(
                t.update()
                .where(t.c.uid == self.uid, t.c.id == key)
                .values(**values, updated=now())
                .returning(t)
            )
            .mappings()
            .one()
        )

    def save(self, result):
        from .models import users

        self.db.execute(
            users.update().where(users.c.id == self.uid).values(updated=now())
        )
        self.db.commit()
        return result
