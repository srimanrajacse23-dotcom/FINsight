"""Private profile documents."""

import sqlalchemy as sa
from alembic import op

revision = "1219"
down_revision = "1218"


def upgrade():
    op.create_table(
        "vault",
        sa.Column("uid", sa.String(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("profile", sa.String(), nullable=False),
        sa.Column("label", sa.LargeBinary(), nullable=False),
        sa.Column("image", sa.LargeBinary(), nullable=False),
        *(
            sa.Column(
                k,
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            )
            for k in ("created", "updated")
        ),
    )
    op.create_index("vault_owner_profile", "vault", ["uid", "profile", "created"])


def downgrade():
    op.drop_table("vault")
