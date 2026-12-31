# Drupal Composer (Ubuntu 24.04 / Drupal 10)

Ubuntu 24.04 LTS image with Apache, PHP 8.4 from `packages.sury.org/php`, Composer 2, and a pinned Drupal 10.6.24 install. Composer packages are updated to the latest versions Drupal 10.6.24 allows.

Drupal 8 and 9 are EOL and are not built from this branch. Drupal 10.6 supports PHP 8.4 and does not support PHP 8.5.

## Tags

| Branch / tag | Ubuntu | PHP | Drupal |
|---|---|---|---|
| `24.04` | 24.04 LTS | 8.4 | 10.6.24 |
| `26.04` | 26.04 LTS | 8.5 | 11.5.1 |
| `22.04` | retired | | |

`22.04` is retired and is no longer built.

`24.04` is built for both `linux/amd64` and `linux/arm64`. `docker pull kiendeleo/drupalcomposer:24.04` selects the image that matches the host.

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
docker build -t kiendeleo/drupalcomposer:24.04 .
docker run -d -p 8080:80 --name drupal10 kiendeleo/drupalcomposer:24.04
```

## Persistence

Compose already persists uploaded files and MariaDB data.

Useful bind mounts if you run the image directly:

- Site files: `/var/www/site/public/web/sites/default/files`
- PHP config: `/etc/php/8.4/`
- Apache vhost: `/etc/apache2/sites-enabled/`

## Logs

`docker logs` shows Apache and PHP. Apache's main error log, which is where `mod_php` writes warnings and fatals, goes to stderr. The access log goes to stdout. `display_errors` stays off, so a visitor does not see the error text. `/var/log/apache2/error.log` inside the container is not used.

The healthcheck requests `/healthz.txt`, then `/` if that file is missing. A volume on `/var/www/site` hides the image's `healthz.txt`. Drupal returns 400 for `Host: 127.0.0.1` when `trusted_host_patterns` does not include it, and that response still counts as healthy because Apache and PHP answered.

Drupal's own watchdog messages still go to the database unless the site enables the core Syslog module.

## PHP 8.4

Ubuntu 24.04 ships PHP 8.3. This image installs PHP 8.4 from Ondřej Surý's `packages.sury.org/php` repository for `noble`, currently 8.4.29. Apache loads `mod_php` for PHP 8.4. `php8.4-opcache` is a separate package on that repository and is installed with the other Drupal extensions.

The build refuses to finish unless `libapache2-mod-php8.4` and `php8.4-common` are at least `8.4.29-2+debsuryorg24.04.1+1`. Rebuild and recreate the container after pulling this change. A container that is already running keeps the old PHP until it is replaced.

Apache `mod_php` is the highest-risk SAPI for php2shell (CVE-2026-109618 and CVE-2026-109619). PHP 8.4.29 is past that fix. There is no configuration workaround that closes both bugs. Updating the packages is the fix.

## What this branch changed

- Publish `kiendeleo/drupalcomposer:24.04` for both `linux/amd64` and `linux/arm64`. Pull requests build both architectures and do not push.
- Install PHP 8.4 from `packages.sury.org/php` for `noble`, with a floor of `8.4.29-2+debsuryorg24.04.1+1`
- Run `apt-get upgrade` so Ubuntu packages move to their latest versions
- Pinned Drupal 10.6.24, the final Drupal 10 security release (SA-CORE-2026-020), instead of whatever Packagist returns at build time
- Replace `drupal/core-recommended` with `drupal/core` 10.6.24 and run `composer update --with-all-dependencies`, so every installed Composer package moves to the latest version Drupal 10.6.24 allows. `egulias/email-validator` stays at 4.0.4: 4.0.5, 4.0.6, and 4.0.7 require `doctrine/lexer` `^3.0.3`, and Drupal 10.6.24 requires `doctrine/lexer` `^2`. The build fails if `composer audit` still reports an advisory. `PKSA-jny8-frgs-hf8q` / `CVE-2026-15917` is ignored: [SA-CORE-2026-011](https://www.drupal.org/sa-core-2026-011) affects Drupal 11.2 and newer, and 10.6.24 is the final Drupal 10 release. Packagist's `<11.3.14` range still matches 10.6.24. `PKSA-drj8-zmg7-q2hs`, `PKSA-q5t3-8g8c-p7t9`, and `PKSA-vkg8-98zx-4wms` remain on `egulias/email-validator` 4.0.4 because no Drupal 10.6-compatible patched release exists
- Remove `composer.lock` files under `vendor/` and Drupal core test fixtures after audit. The project lock at `/var/www/site/public/composer.lock` stays, so scanners do not treat unused fixtures as installed applications
- Fail the image build if the PHP 8.4 packages are older than `8.4.29-2+debsuryorg24.04.1+1`
- Set `zend.assertions = -1` in the PHP drop-in, which Drupal 10.6.24 recommends for production and which cannot be set from `.htaccess`
- Allow Drupal's `.htaccess` to use `Require`, `Options`, and `DirectoryIndex`. `AllowOverride FileInfo` alone makes Apache return 500 for every request
- Send Apache and PHP error logs to stderr, and the access log to stdout, so `docker logs` shows them
- Official Composer image instead of `curl | php`
- Dropped unused packages (`lynx`, `nano`, `git`, `php-fpm`)
- Added `php-intl` and a Drupal PHP drop-in (`display_errors=Off`, `expose_php=Off`)
- Tightened Apache (no directory listing, no 2.2 `Order` syntax, security headers, no PHP in `files/`)
- Application code owned by `root:www-data`; only `sites/default` is writable by the web user
- Healthcheck and Compose stack with MariaDB 11

Put TLS in front of this container (Caddy, Traefik, or a host reverse proxy). The image itself still listens on HTTP port 80.
