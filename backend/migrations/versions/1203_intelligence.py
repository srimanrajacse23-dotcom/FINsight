"""Owner-scoped insight bookmarks and dismissals."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "1203"
down_revision = "76b3af5f6105"


def upgrade():
    op.create_table(
        "insight_history",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("payload", JSONB(), nullable=False),
        sa.Column("status", sa.String(), nullable=False, server_default="saved"),
        *[
            sa.Column(
                k,
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            )
            for k in ("created", "updated")
        ],
    )


def downgrade():
    op.drop_table("insight_history")
