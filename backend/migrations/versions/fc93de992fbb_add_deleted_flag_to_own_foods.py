"""add deleted flag to own foods

Revision ID: fc93de992fbb
Revises: 69339f79e766
Create Date: 2026-12-08 07:28:55.110526
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "fc93de992fbb"
down_revision: str | Sequence[str] | None = "69339f79e766"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "foods",
        sa.Column(
            "deleted", sa.Boolean(), server_default=sa.text("false"), nullable=False
        ),
    )
    op.create_check_constraint(
        "foods_deleted_own", "foods", "NOT deleted OR owner_id IS NOT NULL"
    )


def downgrade() -> None:
    op.drop_constraint("foods_deleted_own", "foods", type_="check")
    op.drop_column("foods", "deleted")
