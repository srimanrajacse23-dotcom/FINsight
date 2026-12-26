"""Daily Personal forecast and health records."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "1205"
down_revision = "1203"


def upgrade():
    op.create_table(
        "forecast_history",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("payload", JSONB(), nullable=False),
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
    op.drop_table("forecast_history")
