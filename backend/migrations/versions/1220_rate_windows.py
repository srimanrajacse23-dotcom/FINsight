"""Shared hosted request windows, separate from personal records."""

import sqlalchemy as sa
from alembic import op

revision = "1220"
down_revision = "1219"


def upgrade():
    op.create_table(
        "request_windows",
        sa.Column("bucket", sa.String(), primary_key=True),
        sa.Column("hits", sa.ARRAY(sa.Float()), nullable=False),
        sa.Column("expires", sa.Float(), nullable=False),
    )
    op.create_index("window_expiry", "request_windows", ["expires"])


def downgrade():
    op.drop_table("request_windows")
