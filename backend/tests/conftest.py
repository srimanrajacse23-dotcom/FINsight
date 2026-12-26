import os

from alembic import command
from alembic.config import Config
from dotenv import load_dotenv
from sqlalchemy.engine import make_url

load_dotenv()
url = make_url(os.environ["DATABASE_URL"])
assert url.database == "finsight"
os.environ["DATABASE_URL"] = url.set(database="finsight_test").render_as_string(
    hide_password=False
)
command.upgrade(Config("alembic.ini"), "head")
