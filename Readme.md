# Drupal Composer (Ubuntu 26.04 / Drupal 11)

Ubuntu 26.04 LTS image with Apache, PHP 8.5.14 from [packages.sury.org/php](https://packages.sury.org/php/), Composer 2, and a pinned Drupal 11.5.1 install.

Drupal 8 and 9 are EOL and are not built from this branch. Drupal 11.5 supports PHP 8.5. PHP 8.6 is not officially supported on Drupal 11.5.

## Tags

| Branch / tag | Ubuntu | PHP | Drupal |
|---|---|---|---|
| `26.04` | 26.04 LTS | 8.5.14 | 11.5.1 |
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

## PHP and php2shell

The image installs PHP 8.5 from Ondřej Surý's `packages.sury.org/php` repository for `resolute`, using `debsuryorg-archive-keyring.deb` and `/usr/share/keyrings/debsuryorg-archive-keyring.gpg`. Ubuntu 26.04 currently ships PHP 8.5.4. Drupal 11.5 officially supports PHP 8.5, and 8.5.14 is the current upstream 8.5 release.

Apache `mod_php` is the highest-risk SAPI for php2shell (CVE-2026-109618 and CVE-2026-109619). Those issues were fixed in Ubuntu's `8.5.4-0ubuntu1.5` packages ([USN-8948-1](https://ubuntu.com/security/notices/USN-8948-1)) and are included in upstream PHP 8.5.14. The build refuses to finish unless `libapache2-mod-php8.5` and `php8.5-common` are at least `8.5.14-1+debsuryorg26.04.1+1`. Rebuild and recreate the container after pulling this change. A container that is already running keeps the old PHP until it is replaced.

There is no configuration workaround that closes both php2shell bugs. Updating the packages is the fix.

## What this branch changed

- Install PHP 8.5.14 from `packages.sury.org/php` for `resolute`, instead of Ubuntu's PHP 8.5.4 packages
- Run `apt-get upgrade` so installed OS packages move to their latest available versions
- Pin Drupal 11.5.1, which includes the 11.5.0 release and the December 2026 core security fixes, instead of whatever Packagist returns at build time
- Replace `drupal/core-recommended` with `drupal/core` 11.5.1, keep Guzzle on `^8.0.1` and Symfony on `^7.4`, then run `composer update --with-all-dependencies` so every installed Composer package moves to the latest release Drupal 11.5.1 supports. `drupal/core-recommended` exact-pins those dependencies, so leaving it in place would keep the older lock versions. Drupal 11.5 ships Guzzle 8 and Symfony 7.4; an unconstrained update can otherwise install Guzzle 7 and mix in Symfony 8. The build fails if `composer audit` reports an advisory
- Fail the image build if the PHP packages are older than `8.5.14-1+debsuryorg26.04.1+1`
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
