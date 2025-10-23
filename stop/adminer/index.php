<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate');
header('Pragma: no-cache');
header('Expires: 0');

$httpsPort = getenv('STACK_HTTPS_PORT') ?: '8443';
$httpPort = getenv('STACK_HTTP_PORT') ?: '8080';
$homeDir = rtrim((string) ($_SERVER['HOME'] ?? getenv('HOME') ?? ''), '/');
$defaultStack = $homeDir ? $homeDir . '/.ferrosilicon' : '~/.ferrosilicon';
$stackHomeEnv = rtrim((string) getenv('STACK_HOME'), '/');
$stackHome = $stackHomeEnv !== '' ? $stackHomeEnv : $defaultStack;
$dbSocket = getenv('STACK_DB_SOCKET') ?: ($stackHome . '/var/run/mariadb.sock');
$defaultUser = 'dev';
$defaultPassword = 'dev';
$defaultServer = '127.0.0.1';
$adminerFilename = getenv('STACK_ADMINER_FILENAME') ?: 'adminer.php';
$stackWebroot = $stackHome . '/var/www';
$phpIniPath = $stackHome . '/etc/php/8.2/php.ini';
$directAdminer = sprintf('https://127.0.0.1:%s/adminer/%s', $httpsPort, rawurlencode($adminerFilename));
$helperUrl = sprintf('https://127.0.0.1:%s/adminer/', $httpsPort);
$phpInfoUrl = sprintf('https://127.0.0.1:%s/adminer/phpinfo.php', $httpsPort);
$documentationUrl = 'https://github.com/GarisNOL/FerroSilicon';
$stackDbPort = getenv('STACK_DB_PORT') ?: '3306';

$socketStatus = 'warning';

if ($dbSocket !== '') {
    if (file_exists($dbSocket) && is_readable($dbSocket)) {
        $socketStatus = 'success';
    } else {
        $socketStatus = 'danger';
    }
}

$connectionStatus = 'warning';
$connectionMessage = 'Belum mencoba koneksi.';

if ($socketStatus === 'success') {
    mysqli_report(MYSQLI_REPORT_OFF);
    $link = @mysqli_connect($defaultServer, $defaultUser, $defaultPassword, '', 0, $dbSocket);
    if ($link instanceof mysqli) {
        $connectionStatus = 'success';
        $connectionMessage = 'Koneksi sukses menggunakan dev/dev.';
        mysqli_close($link);
    } else {
        $connectionStatus = 'warning';
        $connectionMessage = mysqli_connect_error() ?: 'Tidak dapat terhubung, jalankan skrip SQL di bawah.';
    }
} elseif ($dbSocket === '') {
    $connectionMessage = 'Env STACK_DB_SOCKET belum diatur.';
} else {
    $connectionMessage = 'Tidak dapat menjangkau socket. Jalankan layanan MariaDB lalu coba lagi.';
}

$statusBadge = static function (string $status): array {
    return match ($status) {
        'success' => ['label' => 'Tersedia', 'variant' => 'success'],
        'danger' => ['label' => 'Periksa', 'variant' => 'danger'],
        default => ['label' => 'Perlu Pengecekan', 'variant' => 'warning'],
    };
};

$createUserSql = <<<SQL
CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
CREATE USER 'dev'@'127.0.0.1' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL;

$nicePath = static function (string $path) use ($homeDir): string {
    if ($homeDir && str_starts_with($path, $homeDir . '/')) {
        return '~/' . ltrim(substr($path, strlen($homeDir) + 1), '/');
    }
    return $path;
};

$formatPath = static function (string $path) use ($nicePath): string {
    $pretty = $nicePath($path);
    $escaped = htmlspecialchars($pretty, ENT_QUOTES);
    return str_replace('/', '/&#8203;', $escaped);
};

$heroNotes = [
    'Gunakan tombol di atas untuk memeriksa database atau mengelola stack.',
    'FAQ dan panduan konfigurasi tersedia di repositori GitHub Ferro.',
];

// Tidak ada menu di topbar/header — semua tombol hanya di hero
$topbarLinks = [];

$heroActions = [
    [
        'label' => 'FerroSilicon Friends',
        'href' => $helperUrl,
        'style' => 'secondary',
    ],
    [
        'label' => 'PHP Info',
        'href' => $phpInfoUrl,
        'style' => 'secondary',
    ],
    [
        'label' => 'Dokumentasi',
        'href' => $documentationUrl,
        'target' => '_blank',
        'style' => 'secondary',
    ],
    [
        'label' => 'PHPMyAdmin',
        'href' => $directAdminer,
        'target' => '_blank',
        'style' => 'primary',
    ],
];

$heroStats = [
    [
        'label' => 'HTTP PORT',
        'value' => $httpPort,
    ],
    [
        'label' => 'HTTPS PORT',
        'value' => $httpsPort,
    ],
    [
        'label' => 'STACK HOME',
        'value' => $formatPath($stackHome),
        'code' => true,
    ],
    [
        'label' => 'MARIADB SOCKET',
        'value' => $dbSocket !== '' ? $formatPath($dbSocket) : 'Tidak tersedia',
        'code' => $dbSocket !== '',
        'status' => $statusBadge($socketStatus),
    ],
    [
        'label' => 'KONEKSI DEV/DEV',
        'value' => $connectionMessage,
        'status' => $statusBadge($connectionStatus),
    ],
];

$fpmModeLabel = stripos(PHP_SAPI, 'fpm') !== false ? 'FPM-FCGI' : strtoupper((string) PHP_SAPI);
$pdoServiceValue = $connectionStatus === 'success'
    ? 'Terkoneksi via PDO (dev/dev).'
    : $connectionMessage;

$opcacheActive = extension_loaded('Zend OPcache') && filter_var(ini_get('opcache.enable'), FILTER_VALIDATE_BOOL);

$primaryServices = [
    [
        'label' => 'PHP Runtime',
        'status' => ['label' => 'Online', 'variant' => 'success'],
        'description' => sprintf('PHP %s • %s', PHP_VERSION, $fpmModeLabel),
    ],
    [
        'label' => 'PDO MySQL',
        'status' => match ($connectionStatus) {
            'success' => ['label' => 'Terkoneksi', 'variant' => 'success'],
            'danger' => ['label' => 'Periksa', 'variant' => 'danger'],
            default => ['label' => 'Perlu Pengecekan', 'variant' => 'warning'],
        },
        'description' => $pdoServiceValue,
    ],
    [
        'label' => 'OPcache',
        'status' => $opcacheActive
            ? ['label' => 'Aktif', 'variant' => 'success']
            : ['label' => 'Nonaktif', 'variant' => 'warning'],
        'description' => $opcacheActive
            ? 'Siap'
            : 'Aktifkan OPcache agar performa produksi lebih baik.',
    ],
];

$adminerConfigTable = [
    [
        'label' => 'Stack Home',
        'value' => $formatPath($stackHome),
        'copy'  => $nicePath($stackHome),
        'code' => true,
    ],
    [
        'label' => 'Webroot',
        'value' => $formatPath($stackWebroot),
        'copy'  => $nicePath($stackWebroot),
        'code' => true,
    ],
    [
        'label' => 'php.ini',
        'value' => $formatPath($phpIniPath),
        'copy'  => $nicePath($phpIniPath),
        'code' => true,
    ],
    [
        'label' => 'Socket MariaDB',
        'value' => $dbSocket !== '' ? $formatPath($dbSocket) : 'Tidak tersedia',
        'copy'  => $dbSocket !== '' ? $nicePath($dbSocket) : null,
        'code' => $dbSocket !== '',
    ],
];

$checklistItems = [
    'Jalankan <code>./scripts/ferroctl status</code> untuk memastikan semua layanan aktif.',
    sprintf(
        'Letakkan proyek di <code class="fs-path">%s/sites</code> lalu kelola virtual host melalui aplikasi.',
        $formatPath($stackWebroot)
    ),
    'Buat database atau user tambahan di <strong>PHPMyAdmin</strong> bila diperlukan.',
];
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>FerroSilicon Friends</title>
    <link rel="stylesheet" href="/assets/style.css">
    <link rel="stylesheet" href="/adminer/fs-wrapper.css">
</head>
<body class="fs-body fs-friends">
<header class="fs-topbar">
    <div class="fs-container fs-topbar-inner">
        <div class="fs-brand">
            <span class="fs-brand-badge">FS</span>
            <span class="fs-brand-label">FerroSilicon Stack</span>
        </div>
        <?php if (!empty($topbarLinks)): ?>
            <nav class="fs-topbar-nav">
                <?php foreach ($topbarLinks as $link): ?>
                    <a
                        href="<?= htmlspecialchars($link['href'], ENT_QUOTES) ?>"
                        <?php if (!empty($link['target'])): ?>
                            target="<?= htmlspecialchars($link['target'], ENT_QUOTES) ?>" rel="noopener"
                        <?php endif; ?>
                    >
                        <?= htmlspecialchars($link['label'], ENT_QUOTES) ?>
                    </a>
                <?php endforeach; ?>
            </nav>
        <?php endif; ?>
    </div>
</header>

<main class="fs-main">
    <section class="fs-hero">
        <div class="fs-container fs-hero-grid">
            <div class="fs-hero-copy">
                <h1>FerroSilicon Friends</h1>
                <p>Ringkasan stack, kredensial, serta akses cepat ke alat bantu harian. Gunakan kartu di bawah untuk membuka fitur yang Anda butuhkan.</p>

                <?php
                $heroTiles = [
                    [
                        'label' => 'FerroSilicon Friends',
                        'desc' => 'Ringkasan stack & kredensial.',
                        'href' => $helperUrl,
                        'variant' => 'neutral',
                        'target' => '',
                        'icon' => 'friends',
                    ],
                    [
                        'label' => 'PHP Info',
                        'desc' => 'Detail konfigurasi PHP aktif.',
                        'href' => $phpInfoUrl,
                        'variant' => 'neutral',
                        'target' => '',
                        'icon' => 'php',
                    ],
                    [
                        'label' => 'Dokumentasi',
                        'desc' => 'Panduan penggunaan & FAQ.',
                        'href' => $documentationUrl,
                        'variant' => 'neutral',
                        'target' => '_blank',
                        'icon' => 'docs',
                    ],
                    [
                        'label' => 'PHPMyAdmin',
                        'desc' => 'Kelola database tampilan penuh.',
                        'href' => $directAdminer,
                        'variant' => 'primary',
                        'target' => '_blank',
                        'icon' => 'db',
                    ],
                ];
                ?>

                <div class="fs-actions-grid">
                    <?php foreach ($heroTiles as $tile): ?>
                        <a class="fs-action-card <?= $tile['variant'] === 'primary' ? 'is-primary' : '' ?>" href="<?= htmlspecialchars($tile['href'], ENT_QUOTES) ?>" <?= $tile['target'] ? 'target="' . htmlspecialchars($tile['target'], ENT_QUOTES) . '" rel="noopener"' : '' ?>>
                            <span class="fs-action-icon">
                                <?php if ($tile['icon'] === 'db'): ?>
                                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M12 3c4.418 0 8 1.343 8 3s-3.582 3-8 3-8-1.343-8-3 3.582-3 8-3Zm0 7c4.418 0 8 1.343 8 3s-3.582 3-8 3-8-1.343-8-3 3.582-3 8-3Zm8 6c0 1.657-3.582 3-8 3s-8-1.343-8-3" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>
                                <?php elseif ($tile['icon'] === 'php'): ?>
                                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M4 12c0-3.866 3.582-7 8-7s8 3.134 8 7-3.582 7-8 7-8-3.134-8-7Z" stroke="currentColor" stroke-width="1.6"/><path d="M8.5 13.5h1.2c.994 0 1.8-.806 1.8-1.8V9.3h-1.5v2.4H8.5V9.3H7v5.4h1.5v-1.2Zm6 0h1.2c.994 0 1.8-.806 1.8-1.8V9.3h-1.5v2.4H14.5V9.3H13v5.4h1.5v-1.2Z" fill="currentColor"/></svg>
                                <?php elseif ($tile['icon'] === 'docs'): ?>
                                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M8 3h5.172a2 2 0 0 1 1.414.586l3.828 3.828A2 2 0 0 1 19 8.828V20a1 1 0 0 1-1 1H8a5 5 0 0 1-5-5V8a5 5 0 0 1 5-5Z" stroke="currentColor" stroke-width="1.6"/><path d="M14 3v4a1 1 0 0 0 1 1h4" stroke="currentColor" stroke-width="1.6"/></svg>
                                <?php else: ?>
                                    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M7 12a5 5 0 0 1 10 0v6H7v-6Z" stroke="currentColor" stroke-width="1.6"/><path d="M12 7V5m0 16v-2" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>
                                <?php endif; ?>
                            </span>
                            <span class="fs-action-meta">
                                <strong><?= htmlspecialchars($tile['label'], ENT_QUOTES) ?></strong>
                                <span class="fs-action-desc"><?= htmlspecialchars($tile['desc'], ENT_QUOTES) ?></span>
                            </span>
                            <span class="fs-action-arrow" aria-hidden="true">→</span>
                        </a>
                    <?php endforeach; ?>
                </div>
                <ul class="fs-hero-notes">
                    <?php foreach ($heroNotes as $note): ?>
                        <li><?= htmlspecialchars($note, ENT_QUOTES) ?></li>
                    <?php endforeach; ?>
                </ul>
            </div>
            <aside class="fs-hero-panel">
                <h3>Ringkasan Lingkungan</h3>
                <dl class="fs-metric-list">
                    <?php foreach ($heroStats as $stat): ?>
                        <div class="fs-metric">
                            <dt><?= htmlspecialchars($stat['label'], ENT_QUOTES) ?></dt>
                            <dd>
                                <?php if (!empty($stat['code'])): ?>
                                    <code class="fs-path"><?= $stat['value'] ?></code>
                                <?php else: ?>
                                    <?= is_string($stat['value']) ? htmlspecialchars($stat['value'], ENT_QUOTES) : htmlspecialchars((string) $stat['value'], ENT_QUOTES) ?>
                                <?php endif; ?>
                                <?php $status = $stat['status'] ?? null; ?>
                                <?php if (is_array($status)): ?>
                                    <span class="fs-status-badge <?= htmlspecialchars($status['variant'], ENT_QUOTES) ?>">
                                        <?= htmlspecialchars($status['label'], ENT_QUOTES) ?>
                                    </span>
                                <?php endif; ?>
                            </dd>
                        </div>
                    <?php endforeach; ?>
                </dl>
            </aside>
        </div>
    </section>

    <section class="fs-section">
        <div class="fs-container">
            <h2>Ringkasan Stack</h2>
            <div class="fs-card-grid">
                <article class="fs-card fs-card--accent">
                    <div class="fs-card-header">
                        <span class="fs-card-icon icon-service" aria-hidden="true">
                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M4 7a2 2 0 0 1 2-2h3l2-2h2l2 2h3a2 2 0 0 1 2 2v3l2 2v2l-2 2v3a2 2 0 0 1-2 2h-3l-2 2h-2l-2-2H6a2 2 0 0 1-2-2v-3l-2-2v-2l2-2V7Z" stroke="currentColor" stroke-width="1.6"/></svg>
                        </span>
                        <h3>Layanan Utama</h3>
                    </div>
                    <ul class="fs-service-list">
                        <?php foreach ($primaryServices as $service): ?>
                            <?php
                            $icon = 'generic';
                            switch ($service['label']) {
                                case 'PHP Runtime':
                                    $icon = 'php';
                                    break;
                                case 'PDO MySQL':
                                    $icon = 'db';
                                    break;
                                case 'OPcache':
                                    $icon = 'rocket';
                                    break;
                            }
                            ?>
                            <li class="fs-service-item">
                                <div class="fs-service-row">
                                    <span class="fs-service-icon icon-<?= htmlspecialchars($icon, ENT_QUOTES) ?>" aria-hidden="true">
                                        <?php if ($icon === 'php'): ?>
                                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M4 12c0-3.866 3.582-7 8-7s8 3.134 8 7-3.582 7-8 7-8-3.134-8-7Z" stroke="currentColor" stroke-width="1.6"/><path d="M8.5 13.5h1.2c.994 0 1.8-.806 1.8-1.8V9.3h-1.5v2.4H8.5V9.3H7v5.4h1.5v-1.2Zm6 0h1.2c.994 0 1.8-.806 1.8-1.8V9.3h-1.5v2.4H14.5V9.3H13v5.4h1.5v-1.2Z" fill="currentColor"/></svg>
                                        <?php elseif ($icon === 'db'): ?>
                                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 4c4.418 0 8 1.343 8 3s-3.582 3-8 3-8-1.343-8-3 3.582-3 8-3Zm0 7c4.418 0 8 1.343 8 3s-3.582 3-8 3-8-1.343-8-3 3.582-3 8-3Z" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>
                                        <?php elseif ($icon === 'rocket'): ?>
                                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M14 3l7 7-4 1-3-3 0-5Z" stroke="currentColor" stroke-width="1.6"/><path d="M9 8L3 14l4 4 6-6-4-4Z" stroke="currentColor" stroke-width="1.6"/><path d="M7 13l4 4" stroke="currentColor" stroke-width="1.6"/></svg>
                                        <?php else: ?>
                                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="8" stroke="currentColor" stroke-width="1.6"/></svg>
                                        <?php endif; ?>
                                    </span>
                                    <div class="fs-service-meta">
                                        <strong><?= htmlspecialchars($service['label'], ENT_QUOTES) ?></strong>
                                        <?php if (!empty($service['description'])): ?>
                                            <p class="fs-service-description"><?= htmlspecialchars($service['description'], ENT_QUOTES) ?></p>
                                        <?php endif; ?>
                                        <?php if (!empty($service['path'])): ?>
                                            <code class="fs-path"><?= $service['path'] ?></code>
                                        <?php endif; ?>
                                    </div>
                                    <?php if (!empty($service['status'])): ?>
                                        <span class="fs-status-badge <?= htmlspecialchars($service['status']['variant'], ENT_QUOTES) ?>">
                                            <?= htmlspecialchars($service['status']['label'], ENT_QUOTES) ?>
                                        </span>
                                    <?php endif; ?>
                                </div>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                </article>

                <article class="fs-card fs-card--fields">
                    <div class="fs-card-header">
                        <span class="fs-card-icon icon-config" aria-hidden="true">
                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 3l2.2 2.2 3.1-.6.6 3.1L20 10l-2.2 2.2.6 3.1-3.1.6L12 18l-2.2-2.2-3.1.6-.6-3.1L4 10l2.2-2.2-.6-3.1 3.1.6L12 3Z" stroke="currentColor" stroke-width="1.6"/></svg>
                        </span>
                        <h3>Direktori &amp; Konfigurasi</h3>
                    </div>
                    <dl class="fs-credentials">
                        <?php foreach ($adminerConfigTable as $entry): ?>
                            <div class="fs-credential-row">
                                <dt><?= htmlspecialchars($entry['label'], ENT_QUOTES) ?></dt>
                                <?php if (!empty($entry['copy'])): ?>
                                    <button class="fs-copy" type="button" data-copy="<?= htmlspecialchars((string) $entry['copy'], ENT_QUOTES) ?>" aria-label="Salin">
                                        <svg class="fs-icon fs-icon-copy" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/><rect x="4" y="4" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/></svg>
                                        <svg class="fs-icon fs-icon-check" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M5 13l4 4L19 7" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
                                    </button>
                                <?php endif; ?>
                                <dd>
                                    <?php if (!empty($entry['code'])): ?>
                                        <code class="fs-path"><?= $entry['value'] ?></code>
                                    <?php else: ?>
                                        <?= htmlspecialchars($entry['value'], ENT_QUOTES) ?>
                                    <?php endif; ?>
                                </dd>
                            </div>
                        <?php endforeach; ?>
                    </dl>
                </article>

                <article class="fs-card fs-card--fields">
                    <div class="fs-card-header">
                        <span class="fs-card-icon icon-credentials" aria-hidden="true">
                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M15 11a5 5 0 1 0-9.9 1h.4L8 14l2-2 1 1 2-2 1.5 1.5h3.6L20 14l-2 2-2-2-2 2-2-2-2 2-4-4H5.1A5 5 0 0 0 15 11Z" stroke="currentColor" stroke-width="1.6"/></svg>
                        </span>
                        <h3>Kredensial Dev</h3>
                    </div>
                    <p class="fs-card-note">Nilai default untuk pengembangan lokal.</p>
                    <dl class="fs-credentials">
                        <div class="fs-credential-row">
                            <dt>Server</dt>
                            <button class="fs-copy" type="button" data-copy="<?= htmlspecialchars($defaultServer, ENT_QUOTES) ?>" aria-label="Salin">
                                <svg class="fs-icon fs-icon-copy" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/><rect x="4" y="4" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/></svg>
                                <svg class="fs-icon fs-icon-check" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M5 13l4 4L19 7" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
                            </button>
                            <dd>
                                <code><?= htmlspecialchars($defaultServer, ENT_QUOTES) ?></code>
                                <span class="fs-divider">/</span>
                                <code>localhost</code>
                            </dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Port</dt>
                            <button class="fs-copy" type="button" data-copy="<?= htmlspecialchars($stackDbPort, ENT_QUOTES) ?>" aria-label="Salin">
                                <svg class="fs-icon fs-icon-copy" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/><rect x="4" y="4" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/></svg>
                                <svg class="fs-icon fs-icon-check" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M5 13l4 4L19 7" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
                            </button>
                            <dd>
                                <code><?= htmlspecialchars($stackDbPort, ENT_QUOTES) ?></code>
                            </dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Username</dt>
                            <button class="fs-copy" type="button" data-copy="<?= htmlspecialchars($defaultUser, ENT_QUOTES) ?>" aria-label="Salin">
                                <svg class="fs-icon fs-icon-copy" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/><rect x="4" y="4" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/></svg>
                                <svg class="fs-icon fs-icon-check" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M5 13l4 4L19 7" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
                            </button>
                            <dd>
                                <code><?= htmlspecialchars($defaultUser, ENT_QUOTES) ?></code>
                            </dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Password</dt>
                            <button class="fs-copy" type="button" data-copy="<?= htmlspecialchars($defaultPassword, ENT_QUOTES) ?>" aria-label="Salin">
                                <svg class="fs-icon fs-icon-copy" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/><rect x="4" y="4" width="11" height="11" rx="2.2" stroke="currentColor" stroke-width="1.6"/></svg>
                                <svg class="fs-icon fs-icon-check" width="16" height="16" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M5 13l4 4L19 7" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
                            </button>
                            <dd>
                                <code><?= htmlspecialchars($defaultPassword, ENT_QUOTES) ?></code>
                            </dd>
                        </div>
                    </dl>
                    <p class="fs-card-note">Jika perlu membuat ulang user <code>dev</code>, jalankan skrip berikut di terminal:</p>
                    <pre class="fs-terminal"><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
                </article>

                <article class="fs-card fs-card--wide">
                    <div class="fs-card-header">
                        <span class="fs-card-icon icon-steps" aria-hidden="true">
                            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M6 7h12M6 12h8M6 17h4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>
                        </span>
                        <h3>Langkah Selanjutnya</h3>
                    </div>
                    <ul class="fs-checklist">
                        <?php foreach ($checklistItems as $item): ?>
                            <li><?= $item ?></li>
                        <?php endforeach; ?>
                    </ul>
                </article>
            </div>
        </div>
    </section>
</main>

<footer class="fs-footer">
    <div class="fs-container">
        FerroSilicon • <?= date('Y') ?> • Lingkungan pengembangan untuk Apple Silicon
    </div>
</footer>
<script>
  (function () {
    const handler = (e) => {
      const btn = e.target.closest('.fs-copy');
      if (!btn) return;
      const text = btn.getAttribute('data-copy') || '';
      if (!text) return;
      try {
        navigator.clipboard.writeText(text);
        btn.classList.add('is-copied');
        setTimeout(() => { btn.classList.remove('is-copied'); }, 1200);
      } catch (_) {
        // fallback: create a temp textarea
        const ta = document.createElement('textarea');
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        try { document.execCommand('copy'); } catch (_) {}
        document.body.removeChild(ta);
        btn.classList.add('is-copied');
        setTimeout(() => { btn.classList.remove('is-copied'); }, 1200);
      }
    };
    document.addEventListener('click', handler);
  })();
</script>
</body>
</html>
