"""Owner-specific planning records and active schedule lookups."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "1217"
down_revision = "1207"


def upgrade():
    op.create_table(
        "plans",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("profile", sa.String(), nullable=False),
        sa.Column("kind", sa.String(), nullable=False),
        sa.Column("details", JSONB(), nullable=False),
        sa.Column("sequence", sa.Integer(), nullable=False),
        *(
            sa.Column(
                k,
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            )
            for k in ("created", "updated")
        ),
        sa.UniqueConstraint("uid", "profile", "sequence"),
    )
    op.create_index("payment_review", "payments", ["uid", "bill", "status"])
    op.create_index("scheduled_date", "bills", ["uid", "status", "due", "id"])


def downgrade():
    op.drop_index("scheduled_date", table_name="bills")
    op.drop_index("payment_review", table_name="payments")
    op.drop_table("plans")
