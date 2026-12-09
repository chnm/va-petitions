# syntax=docker/dockerfile:1
# "Records of Revolution" — Django portal image for k0s
# (rrchnm-systems/k8s-django app contract): Gunicorn on 8000, uid 10001,
# read-only root filesystem, SQLite on a volume mounted at /data.
#
# No Node: django-tailwind 4.x is standalone (pytailwindcss).
FROM ghcr.io/astral-sh/uv:0.12.18@sha256:3adc3706091ce7c2fe595e669628caedd6d951551b92b258b7e7dbe06d9440bc AS uv

FROM python:3.13-slim-trixie@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7 AS base
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_PROJECT_ENVIRONMENT=/venv \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH=/venv/bin:$PATH \
    DJANGO_SETTINGS_MODULE=config.settings \
    DJANGO_READ_DOT_ENV_FILE=False \
    SQLITE_PATH=/data/db.sqlite3
WORKDIR /app

# Dependencies first, so editing a template doesn't reinstall Django.
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-install-project --no-dev

# pytailwindcss fetches the standalone tailwindcss v4 binary; @source globs in
# styles.css scan /app for class names.
COPY . .
RUN python manage.py tailwind build \
    && test -s theme/static/css/dist/styles.css

# Hermetic CI gate: an in-memory SQLite database and no network; CI builds
# this target and discards it.
FROM base AS test
# A throwaway key long and random enough to pass check --deploy.
ENV DJANGO_SECRET_KEY=test-only-7c1e9a4f2b8d6e3a5f0c7b9d1e4a6c8f2b5d7e9a1c3f6b8d
RUN python manage.py check --deploy --tag security --fail-level WARNING \
    && python manage.py makemigrations --check --dry-run --skip-checks \
    && DJANGO_SECURE_SSL_REDIRECT=False python manage.py test --noinput

FROM base AS runtime
# Empty until the shared workflow passes the triggering commit.
ARG SOURCE_SHA=""
ENV SOURCE_SHA=$SOURCE_SHA
# collectstatic populates STATIC_ROOT so WhiteNoise serves assets with DEBUG off.
RUN DJANGO_SECRET_KEY=build python manage.py collectstatic --no-input --skip-checks \
    && mkdir -p /data && chown 10001:10001 /data
USER 10001:10001
EXPOSE 8000
# One process: the SQLite file takes one writer at a time, and threads share
# the in-process cache. No control socket: it needs a writable $HOME.
CMD ["gunicorn", "config.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "1", "--threads", "8", "--access-logfile", "-", "--no-control-socket"]
