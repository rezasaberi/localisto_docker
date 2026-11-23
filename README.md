# Docker services

Update `backend/.env` (create it from `.env.example` only if it does not exist) with the MySQL service settings and strong `DB_PASSWORD` and `DB_ROOT_PASSWORD` values. `REDIS_PASSWORD` is optional; when set, Redis requires it. The example configures Laravel to use the Docker service names for MySQL, Redis, and Reverb.

Nginx generates a self-signed certificate for `admin.localisto.local`, `api.localisto.local`, and `localisto.local` on first startup and keeps it in a named volume. Browsers will show a trust warning; for production, replace it with a certificate from a trusted issuer.

From the `docker` directory, start the services with:

```sh
docker compose --env-file ../backend/.env up --build -d
```

Only Nginx publishes host ports (80 and 443); the database, Redis, and Reverb ports remain on the internal Docker network. MySQL and Redis data are stored in named volumes. MySQL's initialization credentials are only applied when its data volume is first created, so changing environment values does not rotate credentials in an existing volume.

The Compose files check MySQL and Redis readiness before starting the PHP services, then check PHP-FPM before starting Nginx. Reverb has its own health check, but Nginx does not wait for it. Health checks report service status; they do not automatically restart a running container just because it becomes unhealthy. The queue worker has a 70-second shutdown grace period, slightly longer than its 60-second job timeout, to allow a job to finish during a normal stop.

## Production images

The development Compose file mounts the checked-out backend and frontend into running containers. The production Compose file instead packages the application files into Docker images. An **image** is the packaged template; a **container** is a running instance created from that template.

```sh
IMAGE_TAG=v1.2.0 docker compose -f docker-compose.production.yml --env-file ../backend/.env up --build -d
```

This builds the PHP and Nginx images on the machine where you run the command, then starts containers from them. It does not upload the images to a server or a registry. The PHP image contains the backend source and Composer production dependencies; the Nginx image contains the backend public assets and frontend. Neither image uses host source-code bind mounts. Laravel's `storage` directory remains a named volume shared by the PHP services and mounted read-only in Nginx so uploaded public files survive container replacement.

The production Compose file requires an explicit `IMAGE_TAG`; it does not silently fall back to `latest`. Use a new tag for each build while the Docker setup is changing frequently; the `php`, `queue`, and `reverb` services share the PHP image, and Nginx uses its own image. Production base images for PHP, Composer, Nginx, MySQL, and Redis are pinned by digest, and PECL extensions are version-pinned. To take a security update, deliberately update the relevant pin, build and test the Docker changes, then use a new Docker-project image tag.

The tag does not come from Docker or GitHub automatically; it is a label you provide. A natural choice is the GitHub release tag for the application, such as `v1.2.0`. Build the images when you prepare a new application release, using that same value for both the PHP and Nginx images:

```sh
IMAGE_TAG=v1.2.0 docker compose -f docker-compose.production.yml --env-file ../backend/.env build
IMAGE_TAG=v1.2.0 docker compose -f docker-compose.production.yml --env-file ../backend/.env up -d
```

Production container logs use Docker's local `json-file` driver, rotated at 10 MB per file with five files retained per container (up to about 50 MB per container). This bounds local log-disk use; it does not provide centralized log collection.

The production Compose file sets memory caps for a 4-GB RAM host: PHP 512 MB, Reverb 256 MB, queue 512 MB, MySQL 1.5 GB, Redis 256 MB, and Nginx 128 MB (3,200 MB total, leaving about 900 MB for the OS and Docker). CPU quotas total 3.5 CPUs; lower them if the host has fewer CPU cores. These are starting limits for a small deployment; monitor actual use and adjust if services need more.

The 100-GB storage allocation is a Docker/host setting, not a Compose limit. MySQL, Redis, and Laravel uploads use named volumes that can grow until that Docker storage allocation or the host disk fills. Container logs are separately capped at up to about 50 MB each (about 300 MB across the six services).

Services on the same Compose network can discover one another by service name. Laravel should use `DB_HOST=mysql`; the production Compose file has no special `mysql_localisto` alias. Nginx waits for PHP-FPM to be healthy, but does not wait for Reverb because it can start serving without Reverb; the Reverb proxy becomes available when that service is running.

You do not need to rebuild images just to restart the application or its containers. `docker compose ... up -d` starts the images already built with the selected tag; adding `--build` asks Compose to build them again. While Docker code is changing frequently, use a new tag for every changed build so you can identify which Docker configuration and app snapshot each image contains.

Run database migrations as a deliberate deployment step; they are not run automatically by service startup. After starting the release, run them inside the PHP container:

```sh
IMAGE_TAG=v1.2.0 docker compose -f docker-compose.production.yml --env-file ../backend/.env exec php php artisan migrate --force
```

The commands above build on the machine where you run them. This project does not configure a registry or automatically transfer images to another server, so the production server must have the selected images available. A registry-based workflow would build and publish the release images once, then have the server pull those exact images.
