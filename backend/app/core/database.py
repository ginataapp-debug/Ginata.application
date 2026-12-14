from sqlalchemy import create_engine, event
from sqlalchemy.orm import declarative_base, sessionmaker
from backend.app.core.config import settings

db_url = settings.DATABASE_URL
if db_url.startswith("postgres://"):
    db_url = db_url.replace("postgres://", "postgresql://", 1)

if db_url.startswith("postgresql://") and not db_url.startswith("postgresql+"):
    try:
        import psycopg
    except ImportError:
        try:
            import psycopg2
            db_url = db_url.replace("postgresql://", "postgresql+psycopg2://", 1)
        except ImportError:
            pass

def connection_options(url):
    if url.startswith("sqlite"):
        return {"connect_args": {"check_same_thread": False}}
    if url.startswith(("postgresql:", "postgresql+psycopg:", "postgresql+psycopg2:")):
        # Bound waits for a pool slot and new TLS connections after idle periods.
        return {
            "connect_args": {"connect_timeout": 8, "keepalives_idle": 30,
                             "keepalives_interval": 10, "keepalives_count": 3},
            "pool_timeout": 10,
            "pool_recycle": 600,
        }
    return {}


engine = create_engine(
    db_url,
    **connection_options(db_url),
    echo=False,
    pool_pre_ping=db_url.startswith("postgresql"),
    hide_parameters=True
)

if db_url.startswith("sqlite"):
    @event.listens_for(engine, "connect")
    def set_sqlite_pragma(dbapi_connection, connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.execute("PRAGMA journal_mode=WAL")
        cursor.close()

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
