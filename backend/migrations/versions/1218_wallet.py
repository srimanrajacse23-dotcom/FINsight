"""Simulation directory, receiving requests and payment events."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "1218"
down_revision = "1217"


def upgrade():
    op.create_table(
        "wallet",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("kind", sa.String(), nullable=False),
        sa.Column("details", JSONB(), nullable=False),
        *(
            sa.Column(
                k,
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            )
            for k in ("created", "updated")
        ),
        sa.UniqueConstraint("id"),
    )
    op.create_index("wallet_owner_kind", "wallet", ["uid", "kind", "created"])


def downgrade():
    op.drop_table("wallet")
