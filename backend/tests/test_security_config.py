"""
Security tests for config.py security fixes.

Tests for:
1. SECRET_KEY generation and validation
2. ADMIN_API_KEY validation
3. CORS configuration restrictions
"""
import os
import sys
import pytest
import subprocess


class TestSecretKeySecurity:
    """Tests for SECRET_KEY security fix."""

    def test_secret_key_no_hardcoded_default(self):
        """Verify SECRET_KEY does not have a hardcoded insecure default."""
        # Read the config.py file and check for hardcoded secret
        config_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "app", "core", "config.py"
        )

        with open(config_path, 'r') as f:
            content = f.read()

        # Check that the old hardcoded key is not present
        assert "ginata-secret-forest-green-key-2024" not in content, \
            "Hardcoded SECRET_KEY default found - security vulnerability!"

        # Check that the new secure generation function exists
        assert "_generate_secret_key" in content, \
            "Secret key generation function not found"

        # Check that secrets.token_urlsafe is used
        assert "secrets.token_urlsafe" in content, \
            "Secure random key generation not used"

    def test_secret_key_no_insecure_hardcoded_default(self):
        """Verify SECRET_KEY uses secure fallback, not hardcoded value."""
        config_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "app", "core", "config.py"
        )

        with open(config_path, 'r') as f:
            content = f.read()

        # Verify no hardcoded secret key string is used as default
        # The SECRET_KEY should be a property that generates a key
        assert "SECRET_KEY: str = \"ginata" not in content, \
            "Hardcoded default SECRET_KEY found!"


class TestAdminApiKeyValidation:
    """Tests for ADMIN_API_KEY validation."""

    def test_admin_api_key_rejected_in_production_empty(self, tmp_path):
        """Test that empty ADMIN_API_KEY raises an error in production."""
        # Use subprocess to test in isolation - this ensures fresh module load
        # and proper capture of the error raised during Settings() instantiation
        test_script = '''
import sys
import os

# Set environment before importing
os.environ["ENVIRONMENT"] = "production"
os.environ["ADMIN_API_KEY"] = ""

from pydantic import ValidationError

try:
    # Import the module which creates settings at module level
    import importlib
    if 'app.core.config' in sys.modules:
        del sys.modules['app.core.config']

    from backend.app.core.config import Settings

    # Create a new settings instance to trigger validation
    settings = Settings()
    print("ERROR: Should have raised ValueError for empty ADMIN_API_KEY in production", file=sys.stderr)
    sys.exit(1)
except ValidationError as e:
    if "ADMIN_API_KEY" in str(e):
        print(f"VALIDATION_ERROR: {e}", file=sys.stderr)
        sys.exit(0)
    else:
        print(f"Wrong validation error: {e}", file=sys.stderr)
        sys.exit(1)
except ValueError as e:
    if "ADMIN_API_KEY" in str(e):
        print(f"VALIDATION_ERROR: {e}", file=sys.stderr)
        sys.exit(0)
    else:
        print(f"Wrong error: {e}", file=sys.stderr)
        sys.exit(1)
except Exception as e:
    print(f"Unexpected error: {type(e).__name__}: {e}", file=sys.stderr)
    sys.exit(1)
'''
        # Run the test in a subprocess with isolated environment
        env = os.environ.copy()
        env["ENVIRONMENT"] = "production"
        env["ADMIN_API_KEY"] = ""
        env["SECRET_KEY"] = "test-secret-key-for-testing-only"
        # Add project root to PYTHONPATH so backend module can be found
        # Need parent of backend/ to find backend/ as a package
        project_root = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
            ".."  # Go up to project root
        )
        pythonpath = env.get("PYTHONPATH", "")
        if pythonpath:
            env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
        else:
            env["PYTHONPATH"] = project_root
        # Ensure all values are strings (Windows requirement)
        env = {k: str(v) if v is not None else "" for k, v in env.items()}

        result = subprocess.run(
            [sys.executable, "-c", test_script],
            cwd="E:/ginata Property Management/backend",
            capture_output=True,
            text=True,
            env=env
        )

        assert result.returncode == 0, \
            f"ValueError should be raised for empty ADMIN_API_KEY in production. stderr: {result.stderr}, stdout: {result.stdout}"

    def test_admin_api_key_accepted_in_development(self, tmp_path):
        """Test that empty ADMIN_API_KEY is allowed in development."""
        test_script = '''
import warnings
import sys
import os

# Set environment to development (default)
os.environ["ENVIRONMENT"] = "development"
os.environ.pop("ADMIN_API_KEY", None)

# Enable all warnings
warnings.simplefilter("always")

from backend.app.core.config import Settings

with warnings.catch_warnings(record=True) as w:
    warnings.simplefilter("always")
    settings = Settings()

admin_warnings = [warning for warning in w if "ADMIN_API_KEY" in str(warning.message)]

if len(admin_warnings) > 0:
    print("WARNING_SHOULD_NOT_BE Emitted in development", file=sys.stderr)
    sys.exit(1)

print(f"ADMIN_API_KEY value: {repr(settings.ADMIN_API_KEY)}", file=sys.stderr)
sys.exit(0)
'''
        env = os.environ.copy()
        env["ENVIRONMENT"] = "development"
        env.pop("ADMIN_API_KEY", None)
        env.pop("SECRET_KEY", None)
        # Add project root to PYTHONPATH so backend module can be found
        # Need parent of backend/ to find backend/ as a package
        project_root = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
            ".."  # Go up to project root
        )
        pythonpath = env.get("PYTHONPATH", "")
        if pythonpath:
            env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
        else:
            env["PYTHONPATH"] = project_root

        result = subprocess.run(
            [sys.executable, "-c", test_script],
            cwd="E:/ginata Property Management/backend",
            capture_output=True,
            text=True,
            env=env
        )

        assert result.returncode == 0, \
            f"No warning should be emitted for empty ADMIN_API_KEY in development. stderr: {result.stderr}"

    def test_admin_api_key_validator_exists(self):
        """Verify the ADMIN_API_KEY validator is implemented using model_validator."""
        config_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "app", "core", "config.py"
        )

        with open(config_path, 'r') as f:
            content = f.read()

        # Check for model_validator which is used for post-init validation
        assert "model_validator" in content, \
            "model_validator not found for ADMIN_API_KEY validation"
        assert "ADMIN_API_KEY environment variable must be set" in content, \
            "ADMIN_API_KEY production error message not found"


class TestCorsConfiguration:
    """Tests for CORS configuration security."""

    def test_cors_default_production_restrictive(self, tmp_path):
        """Verify production CORS is restrictive."""
        test_script = '''
import os
import sys

os.environ["ENVIRONMENT"] = "production"
os.environ["SECRET_KEY"] = "test-secret-key-for-testing-only"
os.environ["ADMIN_API_KEY"] = "test-admin-key-for-testing"

from backend.app.core.config import Settings

settings = Settings()

cors_origins = settings.CORS_ALLOWED_ORIGINS
for origin in cors_origins:
    if "localhost" in origin.lower() and "ginata" not in origin.lower():
        print(f"Localhost allowed in production CORS: {origin}", file=sys.stderr)
        sys.exit(1)

print("CORS origins:", cors_origins, file=sys.stderr)
sys.exit(0)
'''
        env = os.environ.copy()
        env["ENVIRONMENT"] = "production"
        env["SECRET_KEY"] = "test-secret-key-for-testing-only"
        env["ADMIN_API_KEY"] = "test-admin-key-for-testing"
        # Add project root to PYTHONPATH so backend module can be found
        # Need parent of backend/ to find backend/ as a package
        project_root = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
            ".."  # Go up to project root
        )
        pythonpath = env.get("PYTHONPATH", "")
        if pythonpath:
            env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
        else:
            env["PYTHONPATH"] = project_root
        # Ensure all values are strings (Windows requirement)
        env = {k: str(v) if v is not None else "" for k, v in env.items()}

        result = subprocess.run(
            [sys.executable, "-c", test_script],
            cwd="E:/ginata Property Management/backend",
            capture_output=True,
            text=True,
            env=env
        )

        assert result.returncode == 0, \
            f"Production CORS should be restrictive. stderr: {result.stderr}"

    def test_cors_development_permissive(self, tmp_path):
        """Verify development CORS allows localhost for testing."""
        test_script = '''
import os
import sys

os.environ["ENVIRONMENT"] = "development"
os.environ["SECRET_KEY"] = "test-secret-key-for-testing-only"

from backend.app.core.config import Settings

settings = Settings()
cors_origins = settings.CORS_ALLOWED_ORIGINS

# Should include localhost for development
localhost_found = any("localhost" in origin or "127.0.0.1" in origin
                     for origin in cors_origins)
if not localhost_found:
    print("Localhost not available in development mode", file=sys.stderr)
    sys.exit(1)

print("CORS origins:", cors_origins, file=sys.stderr)
sys.exit(0)
'''
        env = os.environ.copy()
        env["ENVIRONMENT"] = "development"
        env["SECRET_KEY"] = "test-secret-key-for-testing-only"
        env["ADMIN_API_KEY"] = ""
        # Add project root to PYTHONPATH so backend module can be found
        # Need parent of backend/ to find backend/ as a package
        project_root = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
            ".."  # Go up to project root
        )
        pythonpath = env.get("PYTHONPATH", "")
        if pythonpath:
            env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
        else:
            env["PYTHONPATH"] = project_root
        # Ensure all values are strings (Windows requirement)
        env = {k: str(v) if v is not None else "" for k, v in env.items()}

        result = subprocess.run(
            [sys.executable, "-c", test_script],
            cwd="E:/ginata Property Management/backend",
            capture_output=True,
            text=True,
            env=env
        )

        assert result.returncode == 0, \
            f"Development CORS should allow localhost. stderr: {result.stderr}"

    def test_cors_regex_not_wildcard_http(self, tmp_path):
        """Verify CORS regex doesn't allow all HTTP in production."""
        test_script = '''
import os
import sys
import re

os.environ["ENVIRONMENT"] = "production"
os.environ["SECRET_KEY"] = "test-secret-key-for-testing-only"
os.environ["ADMIN_API_KEY"] = "test-admin-key-for-testing"

from backend.app.core.config import Settings

settings = Settings()
pattern = settings.CORS_ALLOWED_ORIGIN_REGEX

# Should not allow plain HTTP for production
if pattern.startswith("^http://"):
    print("Production CORS regex allows HTTP (insecure)", file=sys.stderr)
    sys.exit(1)

if not pattern.startswith("^https://"):
    print("Production CORS regex should start with ^https://", file=sys.stderr)
    sys.exit(1)

print("CORS regex:", pattern, file=sys.stderr)
sys.exit(0)
'''
        env = os.environ.copy()
        env["ENVIRONMENT"] = "production"
        env["SECRET_KEY"] = "test-secret-key-for-testing-only"
        env["ADMIN_API_KEY"] = "test-admin-key-for-testing"
        # Add project root to PYTHONPATH so backend module can be found
        # Need parent of backend/ to find backend/ as a package
        project_root = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
            ".."  # Go up to project root
        )
        pythonpath = env.get("PYTHONPATH", "")
        if pythonpath:
            env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
        else:
            env["PYTHONPATH"] = project_root
        # Ensure all values are strings (Windows requirement)
        env = {k: str(v) if v is not None else "" for k, v in env.items()}

        result = subprocess.run(
            [sys.executable, "-c", test_script],
            cwd="E:/ginata Property Management/backend",
            capture_output=True,
            text=True,
            env=env
        )

        assert result.returncode == 0, \
            f"Production CORS regex should be HTTPS-only. stderr: {result.stderr}"

    def test_cors_helper_functions_exist(self):
        """Verify CORS helper functions are implemented."""
        config_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "app", "core", "config.py"
        )

        with open(config_path, 'r') as f:
            content = f.read()

        assert "_get_default_cors_origins" in content, \
            "CORS origins helper function not found"
        assert "_get_default_cors_regex" in content, \
            "CORS regex helper function not found"


class TestEnvironmentBasedConfiguration:
    """Tests for environment-aware configuration."""

    def test_environment_variable_detection(self, tmp_path):
        """Test that ENVIRONMENT variable is properly detected."""
        for env in ["development", "staging", "production"]:
            admin_key = "test-admin-key" if env in ("production", "staging") else ""
            test_script = f'''
import os
import sys

os.environ["ENVIRONMENT"] = "{env}"
os.environ["SECRET_KEY"] = "test-secret-key-for-testing-only"
os.environ["ADMIN_API_KEY"] = "{admin_key}"

from backend.app.core.config import Settings

settings = Settings()
assert settings is not None
print("Settings created for {env}", file=sys.stderr)
'''
            env = os.environ.copy()
            env["ENVIRONMENT"] = env
            env["SECRET_KEY"] = "test-secret-key-for-testing-only"
            env["ADMIN_API_KEY"] = admin_key
            # Add project root to PYTHONPATH so backend module can be found
            # Need parent of backend/ to find backend/ as a package
            project_root = os.path.join(
                os.path.dirname(os.path.dirname(__file__)),  # backend/tests -> backend
                ".."  # Go up to project root
            )
            pythonpath = env.get("PYTHONPATH", "")
            if pythonpath:
                env["PYTHONPATH"] = pythonpath + os.pathsep + project_root
            else:
                env["PYTHONPATH"] = project_root
            # Ensure all values are strings (Windows requirement)
            env = {k: str(v) if v is not None else "" for k, v in env.items()}

            result = subprocess.run(
                [sys.executable, "-c", test_script],
                cwd="E:/ginata Property Management/backend",
                capture_output=True,
                text=True,
                env=env
            )

            assert result.returncode == 0, \
                f"Failed for environment {env}. stderr: {result.stderr}"


class TestNoSecretsInCode:
    """Tests to ensure no secrets are hardcoded in code."""

    def test_no_secrets_in_config(self):
        """Verify no actual secrets are in config.py."""
        config_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "app", "core", "config.py"
        )

        with open(config_path, 'r') as f:
            content = f.read()

        # Check that the old insecure defaults are not present
        insecure_defaults = [
            "ginata-secret-forest-green-key-2024",
            "password123",
            "secret123",
            "admin123",
        ]

        for pattern in insecure_defaults:
            # Only fail if found as an actual assignment/default, not in comments
            lines = content.split('\n')
            for line in lines:
                if pattern in line and not line.strip().startswith('#') and 'placeholder' not in line.lower():
                    pytest.fail(f"Insecure default found in config: {pattern}")


class TestEnvExampleExists:
    """Tests for .env.example file."""

    def test_env_example_exists(self):
        """Verify .env.example file exists."""
        env_example_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            ".env.example"
        )

        assert os.path.exists(env_example_path), \
            ".env.example file not found"

    def test_env_example_has_required_fields(self):
        """Verify .env.example contains required security fields."""
        env_example_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            ".env.example"
        )

        with open(env_example_path, 'r') as f:
            content = f.read()

        required_fields = [
            "SECRET_KEY",
            "ADMIN_API_KEY",
        ]

        for field in required_fields:
            assert field in content, \
                f"Required field {field} not found in .env.example"

    def test_env_example_no_actual_secrets(self):
        """Verify .env.example doesn't contain actual secrets."""
        env_example_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            ".env.example"
        )

        with open(env_example_path, 'r') as f:
            content = f.read()

        # Check that placeholder values are used, not actual secrets
        assert "your-secret-key-here" in content or "placeholder" in content.lower(), \
            ".env.example should contain placeholder values, not real secrets"
        assert "your-admin-api-key-here" in content or "placeholder" in content.lower(), \
            ".env.example should contain placeholder values for ADMIN_API_KEY"


class TestGitignoreProtection:
    """Tests for .gitignore protection of sensitive files."""

    def test_gitignore_exists(self):
        """Verify .gitignore exists in project root."""
        # .gitignore is at project root, not in backend/
        gitignore_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "..", ".gitignore"
        )

        assert os.path.exists(gitignore_path), \
            ".gitignore file not found"

    def test_gitignore_protects_env_files(self):
        """Verify .gitignore protects .env files."""
        # .gitignore is at project root, not in backend/
        gitignore_path = os.path.join(
            os.path.dirname(os.path.dirname(__file__)),
            "..", ".gitignore"
        )

        with open(gitignore_path, 'r') as f:
            content = f.read()

        protected_patterns = [".env", "*.env", "*.secret", "*.key"]

        for pattern in protected_patterns:
            assert pattern in content, \
                f".gitignore should protect {pattern} files"