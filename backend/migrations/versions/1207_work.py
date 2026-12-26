"""Scoped work profile activity."""

import sqlalchemy as sa
from alembic import op

revision = "1207"
down_revision = "1205"


def upgrade():
    op.create_table(
        "work_entries",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        *[
            sa.Column(k, sa.String(), nullable=False)
            for k in ("profile", "kind", "label")
        ],
        sa.Column("amount", sa.BigInteger(), nullable=False),
        sa.Column("posted", sa.DateTime(timezone=True), nullable=False),
        sa.Column("sale", sa.String()),
        *[
            sa.Column(
                k,
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            )
            for k in ("created", "updated")
        ],
        sa.ForeignKeyConstraint(
            ["uid", "sale"], ["work_entries.uid", "work_entries.id"]
        ),
        sa.CheckConstraint("amount between 1 and 999999999999"),
        sa.CheckConstraint(
            "(profile='business' and kind in ('receipt','payment')) or (profile='freelancer' and kind in ('receipt','expense')) or (profile='merchant' and kind in ('sale','refund'))"
        ),
        sa.CheckConstraint("(kind='refund') = (sale is not null)"),
    )
    op.create_index("work_dates", "work_entries", ["uid", "profile", "posted"])


def downgrade():
    op.drop_table("work_entries")
