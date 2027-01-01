ARG UBUNTU_VERSION=24.04
FROM ubuntu:${UBUNTU_VERSION}

LABEL org.opencontainers.image.title="Drupal Composer Apache" \
      org.opencontainers.image.description="Ubuntu 24.04, PHP 8.4.29 from packages.sury.org, Drupal 10.6.24" \
      org.opencontainers.image.source="https://github.com/Kiendeleo/docker-apache-php-composer-drupal8" \
      org.opencontainers.image.authors="Kiendeleo <kiendeleo.com>"

# Drupal 10.6 supports PHP 8.4 and does not support PHP 8.5 or 8.6.
# Ubuntu 24.04 ships PHP 8.3, so PHP 8.4 comes from packages.sury.org.
ARG PHP_VERSION=8.4
ARG PHP_MIN_PACKAGE=8.4.29-2+debsuryorg24.04.1+1
ARG DRUPAL_VERSION=10.6.24

ENV DEBIAN_FRONTEND=noninteractive \
    PHP_VERSION=${PHP_VERSION} \
    DRUPAL_VERSION=${DRUPAL_VERSION} \
    APACHE_RUN_USER=www-data \
    APACHE_RUN_GROUP=www-data \
    APACHE_LOG_DIR=/var/log/apache2 \
    APACHE_LOCK_DIR=/var/lock/apache2 \
    APACHE_PID_FILE=/var/run/apache2.pid \
    COMPOSER_ALLOW_SUPERUSER=0 \
    COMPOSER_HOME=/var/www/.composer

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
COPY check-php2shell.sh /usr/local/bin/check-php2shell.sh

# apt-get upgrade brings Ubuntu packages to their latest versions.
# packages.sury.org/php for noble supplies PHP 8.4, including php8.4-opcache
# as its own package. The floor rejects a stale PHP 8.4 build.
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
 && curl -sSLo /tmp/debsuryorg-archive-keyring.deb https://packages.sury.org/debsuryorg-archive-keyring.deb \
 && dpkg -i /tmp/debsuryorg-archive-keyring.deb \
 && rm -f /tmp/debsuryorg-archive-keyring.deb \
 && printf '%s\n' 'deb [signed-by=/usr/share/keyrings/debsuryorg-archive-keyring.gpg] https://packages.sury.org/php/ noble main' \
      > /etc/apt/sources.list.d/php.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      apache2 \
      libapache2-mod-php${PHP_VERSION} \
      php${PHP_VERSION} \
      php${PHP_VERSION}-cli \
      php${PHP_VERSION}-common \
      php${PHP_VERSION}-mysql \
      php${PHP_VERSION}-curl \
      php${PHP_VERSION}-gd \
      php${PHP_VERSION}-bcmath \
      php${PHP_VERSION}-opcache \
      php${PHP_VERSION}-xml \
      php${PHP_VERSION}-mbstring \
      php${PHP_VERSION}-zip \
      php${PHP_VERSION}-intl \
      php${PHP_VERSION}-apcu \
      php${PHP_VERSION}-soap \
      unzip \
 && a2enmod php${PHP_VERSION} rewrite headers \
 && PHP_VERSION="${PHP_VERSION}" PHP_MIN_PACKAGE="${PHP_MIN_PACKAGE}" sh /usr/local/bin/check-php2shell.sh \
 && rm -rf /var/lib/apt/lists/*

RUN printf '%s\n' \
      'short_open_tag = Off' \
      'display_errors = Off' \
      'display_startup_errors = Off' \
      'log_errors = On' \
      'error_reporting = E_ALL' \
      'expose_php = Off' \
      'allow_url_fopen = On' \
      'memory_limit = 256M' \
      'max_execution_time = 120' \
      'upload_max_filesize = 32M' \
      'post_max_size = 32M' \
      'zend.assertions = -1' \
    > /etc/php/${PHP_VERSION}/apache2/conf.d/99-drupal.ini \
 && cp /etc/php/${PHP_VERSION}/apache2/conf.d/99-drupal.ini /etc/php/${PHP_VERSION}/cli/conf.d/99-drupal.ini

COPY apache-config.conf /etc/apache2/sites-enabled/000-default.conf

# drupal/core-recommended exact-pins core dependencies, so a later
# composer update cannot move them. Replace it with drupal/core at
# DRUPAL_VERSION, then update every installed package within Drupal
# 10.6.24's constraints.
# CVE-2026-15917 (PKSA-jny8-frgs-hf8q, SA-CORE-2026-011) affects Drupal 11.2+.
# Packagist records >=11.4.0,<11.4.4|<11.3.14, so the unbound <11.3.14 range
# also matches 10.6.24. There is no newer Drupal 10 release. Ignore that one
# advisory before composer update, otherwise Composer refuses to keep 10.6.24.
# egulias/email-validator 4.0.5, 4.0.6, and 4.0.7 fix PKSA-drj8-zmg7-q2hs,
# PKSA-q5t3-8g8c-p7t9, and PKSA-vkg8-98zx-4wms, but they require
# doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so those
# releases cannot be installed. 4.0.4 is the newest release that still allows
# doctrine/lexer ^2. Pin it so composer update --with-all-dependencies can
# solve, and ignore those three advisories because no Drupal 10.6-compatible
# patched release exists. Do not move Drupal 10 to doctrine/lexer 3.
# Keep composer audit enabled for everything else.
# Nested composer.lock files under vendor/ and core test fixtures are not the
# installed project. The project lock at /var/www/site/public/composer.lock stays.
# composer require re-scaffolds .htaccess; the next step strips zend.assertions.
RUN mkdir -p /var/www/site/public /var/www/.composer /var/www/.cache \
 && chown -R www-data:www-data /var/www/site /var/www/.composer /var/www/.cache \
 && su -s /bin/bash www-data -c "composer create-project drupal/recommended-project:${DRUPAL_VERSION} /var/www/site/public --no-interaction --no-progress" \
 && su -s /bin/bash www-data -c "composer require drush/drush --working-dir=/var/www/site/public --no-interaction --no-progress" \
 && su -s /bin/bash www-data -c "composer config --working-dir=/var/www/site/public --no-interaction --json audit.ignore '{\"PKSA-jny8-frgs-hf8q\":\"CVE-2026-15917 (SA-CORE-2026-011) affects Drupal 11.2 and newer, not Drupal 10. 10.6.24 is the final Drupal 10 release. The Packagist range <11.3.14 still matches it.\",\"CVE-2026-15917\":\"Same advisory as PKSA-jny8-frgs-hf8q.\",\"PKSA-drj8-zmg7-q2hs\":\"egulias/email-validator 4.0.5+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"PKSA-q5t3-8g8c-p7t9\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"PKSA-vkg8-98zx-4wms\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-9h5m-6mj8-8r36\":\"egulias/email-validator 4.0.5+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-gqww-hx7q-rvqm\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-8fc8-4g95-gg3h\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\"}'" \
 && su -s /bin/bash www-data -c "composer config --working-dir=/var/www/site/public --no-interaction --json policy.advisories.ignore-id '{\"PKSA-jny8-frgs-hf8q\":\"CVE-2026-15917 (SA-CORE-2026-011) affects Drupal 11.2 and newer, not Drupal 10. 10.6.24 is the final Drupal 10 release. The Packagist range <11.3.14 still matches it.\",\"CVE-2026-15917\":\"Same advisory as PKSA-jny8-frgs-hf8q.\",\"PKSA-drj8-zmg7-q2hs\":\"egulias/email-validator 4.0.5+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"PKSA-q5t3-8g8c-p7t9\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"PKSA-vkg8-98zx-4wms\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-9h5m-6mj8-8r36\":\"egulias/email-validator 4.0.5+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-gqww-hx7q-rvqm\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\",\"GHSA-8fc8-4g95-gg3h\":\"egulias/email-validator 4.0.6+ fixes this advisory but requires doctrine/lexer ^3.0.3. Drupal 10.6.24 requires doctrine/lexer ^2, so 4.0.4 is the newest compatible release.\"}'" \
 && su -s /bin/bash www-data -c "composer remove drupal/core-recommended --working-dir=/var/www/site/public --no-interaction --no-progress --no-update" \
 && su -s /bin/bash www-data -c "composer require drupal/core:${DRUPAL_VERSION} --working-dir=/var/www/site/public --no-interaction --no-progress --no-update" \
 && su -s /bin/bash www-data -c "composer require egulias/email-validator:4.0.4 --working-dir=/var/www/site/public --no-interaction --no-progress --no-update" \
 && su -s /bin/bash www-data -c "composer update --with-all-dependencies --working-dir=/var/www/site/public --no-interaction --no-progress" \
 && su -s /bin/bash www-data -c "composer audit --no-interaction --working-dir=/var/www/site/public" \
 && find /var/www/site/public/vendor -name 'composer.lock' -delete \
 && find /var/www/site/public/web/core -path '*/tests/*' -name 'composer.lock' -delete \
 && mkdir -p /var/www/site/public/web/sites/default/files \
 && chown -R root:www-data /var/www/site/public \
 && find /var/www/site/public -type d -exec chmod 0750 {} \; \
 && find /var/www/site/public -type f -exec chmod 0640 {} \; \
 && chown -R www-data:www-data /var/www/site/public/web/sites/default \
 && chmod 0770 /var/www/site/public/web/sites/default /var/www/site/public/web/sites/default/files \
 && if [ -d /var/www/site/public/vendor/bin ]; then chmod 0750 /var/www/site/public/vendor/bin/*; fi

# mod_php writes PHP errors to Apache's main ErrorLog, not the vhost one.
# The vhost ErrorLog can be stderr and these messages still land in
# /var/log/apache2/error.log until the main log is stderr too.
# Drupal's .htaccess sets zend.assertions per request. PHP rejects that
# when the ini value is -1 and would log a warning on every hit.
RUN sed -i 's#^ErrorLog .*#ErrorLog /proc/self/fd/2#' /etc/apache2/apache2.conf \
 && printf '%s\n' 'ServerName localhost' > /etc/apache2/conf-available/fqdn.conf \
 && a2enconf fqdn \
 && if grep -q 'php_value zend.assertions' /var/www/site/public/web/.htaccess; then \
      sed -i '/php_value zend.assertions/d' /var/www/site/public/web/.htaccess; \
    fi \
 && printf 'ok\n' > /var/www/site/public/web/healthz.txt \
 && chmod 0644 /var/www/site/public/web/healthz.txt

WORKDIR /var/www/site/public

EXPOSE 80

COPY docker-healthcheck.sh /usr/local/bin/docker-healthcheck.sh
RUN chmod 755 /usr/local/bin/docker-healthcheck.sh

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD ["/usr/local/bin/docker-healthcheck.sh"]

CMD ["/usr/sbin/apache2ctl", "-D", "FOREGROUND"]
