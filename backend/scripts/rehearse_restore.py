"""Local-only restore drill. Run from repository root with python -m backend.scripts.rehearse_restore."""
import os
import subprocess
import tempfile
from decimal import Decimal
from pathlib import Path
from uuid import uuid4

from sqlalchemy import create_engine, inspect, select
from sqlalchemy.engine import make_url
from sqlalchemy.orm import Session


def main():
    source = make_url(os.environ["GINATA_TEST_POSTGRES_URL"])
    if (source.drivername != "postgresql+psycopg" or source.host != "127.0.0.1"
            or source.database != "ginata_test" or not source.username or not source.port or source.query):
        raise ValueError("Use a disposable local ginata_test server on 127.0.0.1 with an explicit port and user")
    # Ignore ambient libpq service, host and database overrides.
    env = {k: v for k, v in os.environ.items() if not k.startswith("PG")}
    env.update(PGHOST=source.host, PGPORT=str(source.port), PGUSER=source.username,
               PGPASSWORD=source.password or "", PGDATABASE="ginata_test")
    os.environ["DATABASE_URL"] = "sqlite://"
    for key in list(os.environ):
        if key.startswith("PG"):
            del os.environ[key]
    from backend.app.models.models import Base, Expense, Organization, Property
    from backend.app.models.booking import BookingMailEvent

    def run(*args):
        subprocess.run(args, check=True, env=env, timeout=90)

    created = []
    try:
        for _ in range(2):
            name = "ginata_drill_" + uuid4().hex
            run("createdb", "--maintenance-db=ginata_test", name)
            created.append(name)
        original, restored = created
        engine = create_engine(source.set(database=original))
        try:
            Base.metadata.create_all(engine)
            with Session(engine) as db, db.begin():
                db.add(Organization(id="synthetic", name="Restore drill"))
                db.flush()
                db.add(Property(id="villa", organization_id="synthetic", name="Test Villa", slug="villa"))
                db.flush()
                db.add(Expense(property_id="villa", organization_id="synthetic", title="Cleaning",
                               amount=Decimal("501.25")))
        finally:
            engine.dispose()
        with tempfile.TemporaryDirectory() as directory:
            dump = Path(directory) / "drill.dump"
            run("pg_dump", "-Fc", "-d", original, "-f", dump)
            run("pg_restore", "--exit-on-error", "--single-transaction", "-d", restored, dump)
        engine = create_engine(source.set(database=restored))
        try:
            with Session(engine) as db:
                row = db.execute(select(Organization.name, Property.name, Expense.amount)
                                 .select_from(Organization).join(Property, Property.organization_id == Organization.id)
                                 .join(Expense, Expense.property_id == Property.id)).one()
                if tuple(row) != ("Restore drill", "Test Villa", Decimal("501.25")):
                    raise RuntimeError("Restored property or expense differs")
                schema = inspect(engine)
                if set(schema.get_table_names()) != set(Base.metadata.tables):
                    raise RuntimeError("Restored tables differ")
                if not any(fk["constrained_columns"] == ["guest_form_id"] and
                           fk["referred_table"] == "guest_form_submissions"
                           for fk in schema.get_foreign_keys(BookingMailEvent.__tablename__)):
                    raise RuntimeError("Restored mail queue is missing its form reference")
                print(f"Restored {len(schema.get_table_names())} tables, property, expense and queue relationship")
        finally:
            engine.dispose()
    finally:
        for name in created:
            run("dropdb", "--maintenance-db=ginata_test", name)


if __name__ == "__main__":
    main()
