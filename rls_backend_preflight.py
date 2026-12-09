
import os
import sys
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

TABLES = [
    "organizations", "host_users", "subscriptions",
    "operational_tasks", "external_calendar_blocks",
    "host_sessions", "host_email_verifications",
    "google_oauth_states", "google_oauth_credentials",
    "properties", "property_units", "guests",
    "reservations", "reservation_guests", "guest_forms",
    "guest_form_submissions", "google_form_sync_states",
    "google_form_responses", "host_notifications",
    "invoices", "invoice_line_items", "payments",
    "payment_allocations", "receipts", "credit_notes",
    "document_templates", "generated_documents",
    "document_delivery_attempts", "audit_logs",
    "org_sequences", "expenses", "property_inventory_items",
    "message_threads", "messages", "message_templates",
    "subscription_plans", "subscription_payments",
    "payment_callback_logs", "manual_payment_verifications",
    "staff_invites", "system_settings", "storage_assets"
]

DATABASE_URL = os.environ.get("DATABASE_URL")

if not DATABASE_URL:
    print("ERROR: DATABASE_URL is not set.")
    sys.exit(1)

try:
    url = make_url(DATABASE_URL)

    # Support older postgres:// connection URLs
    if url.drivername == "postgres":
        url = url.set(drivername="postgresql")

    engine = create_engine(url, pool_pre_ping=True)

    with engine.connect() as conn:
        print("\n=== GINATA BACKEND DATABASE ROLE ===")

        role = conn.execute(text("""
            SELECT
                current_database() AS database_name,
                current_user AS database_role,
                r.rolsuper AS is_superuser,
                r.rolbypassrls AS bypasses_rls,
                r.rolinherit AS inherits_roles
            FROM pg_roles r
            WHERE r.rolname = current_user
        """)).mappings().one()

        for key, value in role.items():
            print(f"{key}: {value}")

        print("\n=== GINATA TABLE PERMISSIONS ===")

        query = text("""
            SELECT
                c.relname AS table_name,
                pg_get_userbyid(c.relowner) AS table_owner,
                c.relrowsecurity AS rls_enabled,
                c.relforcerowsecurity AS force_rls,
                has_table_privilege(current_user, c.oid, 'SELECT') AS can_select,
                has_table_privilege(current_user, c.oid, 'INSERT') AS can_insert,
                has_table_privilege(current_user, c.oid, 'UPDATE') AS can_update,
                has_table_privilege(current_user, c.oid, 'DELETE') AS can_delete
            FROM pg_class c
            JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'public'
              AND c.relkind IN ('r', 'p')
              AND c.relname = ANY(:tables)
            ORDER BY c.relname
        """)

        results = conn.execute(
            query, {"tables": TABLES}
        ).mappings().all()

        for row in results:
            print(
                f"{row['table_name']} | "
                f"owner={row['table_owner']} | "
                f"RLS={row['rls_enabled']} | "
                f"FORCE={row['force_rls']} | "
                f"SELECT={row['can_select']} | "
                f"INSERT={row['can_insert']} | "
                f"UPDATE={row['can_update']} | "
                f"DELETE={row['can_delete']}"
            )

        found = {row["table_name"] for row in results}
        missing = sorted(set(TABLES) - found)

        print(f"\nTables found: {len(found)}")
        print(f"Expected tables: {len(TABLES)}")
        print(f"Missing tables: {missing}")

    engine.dispose()
    print("\nDiagnostic completed. No database changes were made.")

except Exception as error:
    # Do not print connection details or credentials.
    print("\nDiagnostic failed.")
    print("Error type:", type(error).__name__)
    print("Check your private connection settings and Python dependencies.")
    sys.exit(1)
