"""add food log entry units

Revision ID: 69339f79e766
Revises: 450f36aabb64
Create Date: 2026-12-07 09:33:04.063046
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "69339f79e766"
down_revision: str | Sequence[str] | None = "450f36aabb64"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("food_log_entries", sa.Column("unit", sa.Text(), nullable=True))
    op.add_column(
        "food_log_entries", sa.Column("unit_count", sa.Numeric(10, 2), nullable=True)
    )
    op.add_column(
        "food_log_entries", sa.Column("unit_grams", sa.Numeric(10, 3), nullable=True)
    )
    op.create_check_constraint(
        "food_log_unit_complete",
        "food_log_entries",
        "(unit IS NULL) = (unit_count IS NULL) "
        "AND (unit IS NULL) = (unit_grams IS NULL)",
    )


def downgrade() -> None:
    op.drop_constraint("food_log_unit_complete", "food_log_entries", type_="check")
    op.drop_column("food_log_entries", "unit_grams")
    op.drop_column("food_log_entries", "unit_count")
    op.drop_column("food_log_entries", "unit")
