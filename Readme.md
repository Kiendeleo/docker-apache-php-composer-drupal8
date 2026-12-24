# Drupal Composer (Ubuntu 26.04 / Drupal 11)

Ubuntu 26.04 LTS image with Apache, PHP 8.5, Composer 2, and a pinned Drupal 11.5.1 recommended-project install.

Drupal 8 and 9 are EOL and are not built from this branch.

## Tags

| Branch / tag | Ubuntu | PHP | Drupal |
|---|---|---|---|
| `26.04` | 26.04 LTS | 8.5 | 11.5.1 |
| `24.04` | 24.04 LTS | 8.3 | 10.6.24 |
| `22.04` | retired | | |

`22.04` is retired and is no longer built.

`kiendeleo/drupalcomposer:26.04` is published to Docker Hub for `linux/amd64` and `linux/arm64` on pushes to this branch, on a Monday 08:00 UTC schedule, and from a manual workflow run. That same image is also tagged `kiendeleo/drupalcomposer:master` and `kiendeleo/drupalcomposer:latest`. Pull requests build both architectures and do not push.

## Run

```bash
docker compose up --build -d
```

Then open http://localhost:8080 and complete the Drupal installer.

Database settings for Compose:

- Host: `db`
- Database: `drupal`
- Username: `drupal`
- Password: value of `MYSQL_PASSWORD` (default `changeme`)

Copy `.env.example` to `.env` and change the passwords before any non-local use.

Single container (you must supply your own database):

```bash
docker build -t kiendeleo/drupalcomposer:26.04 .
docker run -d -p 8080:80 --name drupal11 kiendeleo/drupalcomposer:26.04
```

## Persistence

Compose already persists uploaded files and MariaDB data.

Useful bind mounts if you run the image directly:

- Site files: `/var/www/site/public/web/sites/default/files`
- PHP config: `/etc/php/8.5/`
- Apache vhost: `/etc/apache2/sites-enabled/`

## Logs

`docker logs` shows Apache and PHP. Apache's main error log, which is where `mod_php` writes warnings and fatals, goes to stderr. The access log goes to stdout. `display_errors` stays off, so a visitor does not see the error text. `/var/log/apache2/error.log` inside the container is not used.

The healthcheck requests `/healthz.txt`, then `/` if that file is missing. A volume on `/var/www/site` hides the image's `healthz.txt`. Drupal returns 400 for `Host: 127.0.0.1` when `trusted_host_patterns` does not include it, and that response still counts as healthy because Apache and PHP answered.

Drupal's own watchdog messages still go to the database unless the site enables the core Syslog module.

## php2shell

Apache `mod_php` is the highest-risk SAPI for php2shell (CVE-2026-109618 and CVE-2026-109619). Ubuntu 26.04 backports the fix and `php -v` still prints 8.5.4. The package revision is what matters.

php2shell is fixed in `8.5.4-0ubuntu1.5` ([USN-8948-1](https://ubuntu.com/security/notices/USN-8948-1)). The build floor is the newer resolute-security package `8.5.4-0ubuntu1.9`, published 2026-12-21 ([USN-9888-1](https://ubuntu.com/security/notices/USN-9888-1)). The build refuses to finish unless `libapache2-mod-php8.5` and `php8.5-common` are at least `8.5.4-0ubuntu1.9`. Rebuild and recreate the container after pulling this change. A container that is already running keeps the old PHP until it is replaced.

There is no configuration workaround that closes both bugs. Updating the packages is the fix.

## What this branch changed

- Pinned Drupal 11.5.1, which includes the 11.5.0 release and the December 2026 core security fixes, instead of whatever Packagist returns at build time
- Update `guzzlehttp/guzzle`, `twig/twig`, and `twig/html-extra` after install. Drupal 11.5.1's lock already pins patched `symfony/mime` 7.4.27, and the same update keeps a later 7.4 patch when `drupal/core-recommended` allows it (`~v7.4.27`). The lock still has `guzzlehttp/guzzle` 8.8.0 (GHSA-jxpx-53gf-mvvw) and `twig/twig` 3.31.1 (CVE-2026-156285, CVE-2026-156286, CVE-2026-156287, and CVE-2026-156288). Core allows `^8.0.1` and `^3.31.1`. The build fails if `composer audit` still reports an advisory
- Fail the image build if the Ubuntu PHP packages are older than `8.5.4-0ubuntu1.9`
- Set `zend.assertions = -1` in the PHP drop-in, which current Drupal recommends for production and which cannot be set from `.htaccess`
- Allow Drupal's `.htaccess` to use `Require`, `Options`, and `DirectoryIndex`. `AllowOverride FileInfo` alone makes Apache return 500 for every request
- Send Apache and PHP error logs to stderr, and the access log to stdout, so `docker logs` shows them
- Official Composer image instead of `curl | php`
- Dropped unused packages (`lynx`, `nano`, `git`, `php-fpm`)
- Added `php-intl` and a Drupal PHP drop-in (`display_errors=Off`, `expose_php=Off`)
- Tightened Apache (no directory listing, no 2.2 `Order` syntax, security headers, no PHP in `files/`)
- Application code owned by `root:www-data`; only `sites/default` is writable by the web user
- Healthcheck and Compose stack with MariaDB 11

Put TLS in front of this container (Caddy, Traefik, or a host reverse proxy). The image itself still listens on HTTP port 80.
