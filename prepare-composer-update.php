<?php

declare(strict_types=1);

// recommended-project pins dependencies through drupal/core-recommended.
// After that metapackage is removed, keep Drupal 11.5.1 on the Guzzle 8 and
// Symfony 7.4 lines it ships, then composer update can refresh every package.
$root = '/var/www/site/public';
$jsonPath = $root . '/composer.json';
$lockPath = $root . '/composer.lock';

$json = json_decode(file_get_contents($jsonPath), true, 512, JSON_THROW_ON_ERROR);
$lock = json_decode(file_get_contents($lockPath), true, 512, JSON_THROW_ON_ERROR);

$json['require']['drupal/core'] = getenv('DRUPAL_VERSION') ?: '11.5.1';
$json['require']['guzzlehttp/guzzle'] = '^8.0.1';

foreach (array_merge($lock['packages'], $lock['packages-dev'] ?? []) as $pkg) {
    if (str_starts_with($pkg['name'], 'symfony/') && preg_match('/^v?7\./', $pkg['version'])) {
        $json['require'][$pkg['name']] = '^7.4';
    }
}

ksort($json['require']);
file_put_contents(
    $jsonPath,
    json_encode($json, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n"
);
