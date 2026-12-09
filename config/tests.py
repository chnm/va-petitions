from unittest import mock

from django.test import TestCase


class HealthCheckTests(TestCase):
    def test_ok_when_database_is_migrated(self):
        response = self.client.get("/health/", HTTP_HOST="unlisted.example")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "ok")

    def test_503_when_database_is_unavailable(self):
        with mock.patch(
            "config.middleware.connection.ensure_connection",
            side_effect=Exception("unable to open database file"),
        ):
            response = self.client.get("/health/")

        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json()["detail"], "database unavailable")

    def test_503_when_migrations_are_pending(self):
        with mock.patch(
            "config.middleware.MigrationExecutor.migration_plan",
            return_value=[("pending", False)],
        ):
            response = self.client.get("/health/")

        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json()["detail"], "migrations pending")
