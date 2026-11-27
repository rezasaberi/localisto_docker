# Docker services

Update `backend/.env` (create it from `.env.example` only if it does not exist) with the MySQL service settings and strong `DB_PASSWORD` and `DB_ROOT_PASSWORD` values. `REDIS_PASSWORD` is optional; when set, Redis requires it. The example configures Laravel to use the Docker service names for MySQL, Redis, and Reverb.

The development Nginx configuration serves `admin.localisto.local`, `api.localisto.local`, and `localisto.local` with a self-signed certificate generated on first startup. Browsers will show a trust warning; these `.local` names and certificates are for local development only.

From the `docker` directory, start the services with:

```sh
docker compose --env-file ../backend/.env up --build -d
```

Only Nginx is exposed publicly on host ports 80 and 443. In production, MySQL's port is published on `127.0.0.1:3306` only, so it is reachable on the server itself but not directly from the public network; Redis and Reverb remain internal to Docker. To connect a database UI such as DBeaver remotely, create an SSH tunnel, for example `ssh -L 3307:127.0.0.1:3306 user@server`, then connect DBeaver to `127.0.0.1:3307` using the database credentials. MySQL and Redis data are stored in named volumes. MySQL's initialization credentials are only applied when its data volume is first created, so changing environment values does not rotate credentials in an existing volume.

The Compose files check MySQL and Redis readiness before starting the PHP services, then check PHP-FPM before starting Nginx. Reverb has its own health check, but Nginx does not wait for it. Health checks report service status; they do not automatically restart a running container just because it becomes unhealthy. The queue worker has a 70-second shutdown grace period, slightly longer than its 60-second job timeout, to allow a job to finish during a normal stop.

## Production images

The development Compose file mounts the checked-out backend and frontend into running containers. The production Compose file instead packages the application files into Docker images. An **image** is the packaged template; a **container** is a running instance created from that template.

Production containers use fixed names such as `php_localisto` and `mysql_localisto`. These are also used by the development Compose file, so run only one stack at a time on the same Docker host.

```sh
IMAGE_TAG=9a12978280fc docker compose -f docker-compose.production.yml --env-file ../backend/.env up --build -d
```

This builds the PHP, Nginx, and Certbot images on the machine where you run the command, then starts containers from them. It does not upload the images to a server or a registry. The PHP image contains the backend source, Composer production dependencies, and Node.js/npm for deployment-time frontend asset builds; the Nginx image contains the backend public assets and frontend. Neither app image uses host source-code bind mounts. Laravel's `storage` directory remains a named volume shared by the PHP services and mounted read-only in Nginx so uploaded public files survive container replacement. The PHP and Nginx containers also share the `app_public_build` volume at `/var/www/public/build`; deployment builds assets in PHP, and Nginx serves the same generated files.

The production Compose file requires an explicit `IMAGE_TAG`; it does not silently fall back to `latest`. The Docker repository's production deploy workflow tags both app images with the 12-character commit SHA of the Docker repository, so each deployment's images identify the exact Docker configuration used to build them. The `php`, `queue`, and `reverb` services share the PHP image, and Nginx uses its own image. Production base images for PHP, Composer, Nginx, MySQL, and Redis are pinned by digest, and PECL extensions are version-pinned. To take a security update, deliberately update the relevant pin, build and test the Docker changes, then deploy the new Docker commit.

Production Nginx serves the storefront at `https://localisto.net`, the Laravel admin at `https://admin.localisto.net`, and the API at `https://api.localisto.net`; HTTP redirects to HTTPS. The frontend selects the API hostname from the current host (`api.localisto.local` in local development and `api.localisto.net` in production). The production-only Nginx config leaves the development `.local` hosts untouched. The Certbot sidecar obtains and renews a trusted Let's Encrypt certificate for all three production domains and shares it with Nginx. Before deploying, point all three domain DNS records (including any AAAA records) to this VPS, allow inbound ports 80 and 443 through the provider firewall, and set `CERTBOT_EMAIL` in the server's `backend/.env`. On first startup, Nginx temporarily serves the ACME challenge endpoint over HTTP; it enables the HTTPS site after Certbot has obtained the certificate. If the initial certificate request fails, Certbot remains running and retries in six hours rather than restarting in a tight loop. Certificate data persists in named volumes and renewal is checked every 12 hours.

For manual production image builds, set `IMAGE_TAG` yourself and use the same value for both the PHP and Nginx images:

```sh
IMAGE_TAG=9a12978280fc docker compose -f docker-compose.production.yml --env-file ../backend/.env build
IMAGE_TAG=9a12978280fc docker compose -f docker-compose.production.yml --env-file ../backend/.env up -d
```

Both Compose files use a shared `x-logging` configuration for every service: Docker's local `json-file` driver, rotated at 10 MB per file with five files retained per container (up to about 50 MB per container). The YAML anchor keeps the settings consistent without repeating the configuration. This bounds local log-disk use; it does not provide centralized log collection.

The production Compose file sets memory caps for a 4-GB RAM host: PHP 512 MB, Reverb 256 MB, queue 512 MB, MySQL 1.5 GB, Redis 256 MB, Nginx 128 MB, and Certbot 128 MB (3,328 MB total, leaving 768 MB for the OS and Docker). CPU quotas total 3.6 CPUs; lower them if the host has fewer CPU cores. These are starting limits for a small deployment; monitor actual use and adjust if services need more.

The 100-GB storage allocation is a Docker/host setting, not a Compose limit. MySQL, Redis, Let's Encrypt certificates, and Laravel uploads use named volumes that can grow until that Docker storage allocation or the host disk fills. Container logs are separately capped at up to about 50 MB each (about 350 MB across the seven services).

Services on the same Compose network can discover one another by service name. Laravel should use `DB_HOST=mysql`; the production Compose file has no special `mysql_localisto` alias. Production PHP services read app URLs and settings such as `APP_ENV=production` and `APP_DEBUG=false` from the backend `.env` passed via `env_file`; the production Compose file does not override them, keeping that file as the source of truth. Nginx waits for PHP-FPM to be healthy, but does not wait for Reverb because it can start serving without Reverb; the Reverb proxy becomes available when that service is running.

You do not need to rebuild images just to restart the application or its containers. `docker compose ... up -d` starts the images already built with the selected tag; adding `--build` asks Compose to build them again. The Docker repository's production deploy workflow creates a commit-SHA tag when it builds, so the exact Docker version is visible in `docker images` and on each running app container.

Run database migrations as a deliberate deployment step; they are not run automatically by service startup. After starting the release, run them inside the PHP container:

```sh
IMAGE_TAG=9a12978280fc docker compose -f docker-compose.production.yml --env-file ../backend/.env exec php php artisan migrate --force
```

The commands above build on the machine where you run them. This project does not configure a registry or automatically transfer images to another server, so the production server must have the selected images available. A registry-based workflow would build and publish the release images once, then have the server pull those exact images.
