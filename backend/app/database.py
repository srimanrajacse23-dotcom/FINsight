import os

from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.orm import Session

load_dotenv()
engine = create_engine(
    os.environ["DATABASE_URL"],
    connect_args={"options": "-c timezone=UTC"},
    pool_pre_ping=True,
    hide_parameters=True,
)


def database():
    with Session(engine, expire_on_commit=False) as db:
        yield db
