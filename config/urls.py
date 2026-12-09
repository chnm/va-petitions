from django.contrib import admin
from django.urls import include, path

# /health/ is answered by config.middleware.HealthCheckMiddleware.
urlpatterns = [
    path("admin/", admin.site.urls),
    path("", include("petitions.urls")),
    path("", include("pages.urls")),
]
