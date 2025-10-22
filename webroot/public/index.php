<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate');
header('Pragma: no-cache');
header('Expires: 0');

$phpVersion = PHP_VERSION;
$sapi = php_sapi_name();
$loadedIni = php_ini_loaded_file();
$additionalIni = php_ini_scanned_files();

$opcacheStatus = [
    'enabled' => false,
    'jit' => false,
    'memory' => null,
];

if (function_exists('opcache_get_status')) {
    $status = opcache_get_status(false);
    if ($status !== false) {
        $opcacheStatus['enabled'] = !empty($status['opcache_enabled']);
        $opcacheStatus['jit'] = !empty($status['jit']['enabled'] ?? false);
        $opcacheStatus['memory'] = isset($status['memory_usage']['used_memory'], $status['memory_usage']['free_memory'], $status['memory_usage']['buffer_size'])
            ? [
                'used' => (int) ($status['memory_usage']['used_memory'] ?? 0),
                'free' => (int) ($status['memory_usage']['free_memory'] ?? 0),
                'buffer' => (int) ($status['memory_usage']['buffer_size'] ?? 0),
            ]
            : null;
    }
}

$httpPort = getenv('STACK_HTTP_PORT') ?: '8080';
$httpsPort = getenv('STACK_HTTPS_PORT') ?: '8443';
$stackDbPort = getenv('STACK_DB_PORT') ?: '3306';
$defaultDomain = getenv('STACK_DEFAULT_DOMAIN') ?: 'local.dev';
$adminerFilename = getenv('STACK_ADMINER_FILENAME') ?: 'adminer.php';

$homeDir = rtrim((string) ($_SERVER['HOME'] ?? getenv('HOME') ?? ''), '/');
$stackHomeEnv = rtrim((string) getenv('STACK_HOME'), '/');
$stackHome = $stackHomeEnv !== '' ? $stackHomeEnv : ($homeDir ? $homeDir . '/.ferrosilicon' : '~/.ferrosilicon');
$stackWebroot = $stackHome . '/var/www';
$phpIniPath = $loadedIni ?: ($stackHome . '/etc/php/8.2/php.ini');
$dbSocket = getenv('STACK_DB_SOCKET') ?: ($stackHome . '/var/run/mariadb.sock');

$helperUrl = sprintf('https://127.0.0.1:%s/adminer/', $httpsPort);
$adminerUrl = sprintf('https://127.0.0.1:%s/adminer/%s', $httpsPort, rawurlencode($adminerFilename));
$previewLocalUrl = sprintf('https://127.0.0.1:%s/', $httpsPort);
$previewHostUrl = sprintf('https://%s:%s', $defaultDomain, $httpsPort);
$documentationUrl = 'https://github.com/GarisNOL/FerroSilicon';

$pdoStatus = [
    'ok' => false,
    'message' => 'Tidak mencoba koneksi.',
];

try {
    $dsn = sprintf('mysql:host=127.0.0.1;port=%s;dbname=', $stackDbPort);
    $pdo = new PDO($dsn, 'dev', 'dev', [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_TIMEOUT => 3,
    ]);
    $pdoStatus['ok'] = true;
    $pdoStatus['message'] = 'Connected using PDO dengan kredensial dev/dev.';
} catch (Throwable $e) {
    $pdoStatus['message'] = 'Connection failed: ' . $e->getMessage();
}

$socketStatus = 'warning';
$socketMessage = 'Env STACK_DB_SOCKET belum diatur.';

if ($dbSocket !== '') {
    if (file_exists($dbSocket) && is_readable($dbSocket)) {
        $socketStatus = 'success';
        $socketMessage = 'Socket siap digunakan.';
    } else {
        $socketStatus = 'danger';
        $socketMessage = 'Socket tidak dapat diakses. Pastikan layanan database aktif.';
    }
}

$formatBytes = static function (?int $bytes): ?string {
    if ($bytes === null) {
        return null;
    }
    $units = ['B', 'KB', 'MB', 'GB'];
    $value = (float) $bytes;
    $unitIndex = 0;
    while ($value >= 1024 && $unitIndex < count($units) - 1) {
        $value /= 1024;
        $unitIndex++;
    }
    return number_format($value, 2) . ' ' . $units[$unitIndex];
};

$statusBadge = static function (string $status): array {
    return match ($status) {
        'success' => ['label' => 'Tersedia', 'variant' => 'success'],
        'danger' => ['label' => 'Periksa', 'variant' => 'danger'],
        default => ['label' => 'Perlu Pengecekan', 'variant' => 'warning'],
    };
};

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

$topbarLinks = [
    [
        'label' => 'Preview',
        'href' => $previewLocalUrl,
    ],
    [
        'label' => 'Adminer Helper',
        'href' => $helperUrl,
    ],
    [
        'label' => 'Adminer',
        'href' => $adminerUrl,
        'target' => '_blank',
    ],
    [
        'label' => 'Dokumentasi',
        'href' => $documentationUrl,
        'target' => '_blank',
    ],
];

$heroActions = [
    [
        'label' => 'Adminer Helper',
        'href' => $helperUrl,
        'style' => 'primary',
    ],
    [
        'label' => 'Buka Adminer',
        'href' => $adminerUrl,
        'target' => '_blank',
        'style' => 'secondary',
    ],
    [
        'label' => 'Preview Situs',
        'href' => $previewHostUrl,
        'target' => '_blank',
        'style' => 'secondary',
    ],
    [
        'label' => 'Dokumentasi',
        'href' => $documentationUrl,
        'target' => '_blank',
        'style' => 'secondary',
    ],
];

$heroStats = [
    [
        'label' => 'HTTP Port',
        'value' => $httpPort,
    ],
    [
        'label' => 'HTTPS Port',
        'value' => $httpsPort,
    ],
    [
        'label' => 'Stack Home',
        'value' => $formatPath($stackHome),
        'code' => true,
    ],
    [
        'label' => 'Webroot',
        'value' => $formatPath($stackWebroot),
        'code' => true,
    ],
    [
        'label' => 'MariaDB Socket',
        'value' => $dbSocket !== '' ? $formatPath($dbSocket) : 'Tidak tersedia',
        'code' => $dbSocket !== '',
        'status' => $statusBadge($socketStatus),
    ],
    [
        'label' => 'PDO dev/dev',
        'value' => $pdoStatus['message'],
        'status' => $pdoStatus['ok']
            ? ['label' => 'Terkoneksi', 'variant' => 'success']
            : ['label' => 'Periksa', 'variant' => 'danger'],
    ],
];

$services = [
    [
        'label' => 'PHP Runtime',
        'status' => ['label' => 'Online', 'variant' => 'success'],
        'description' => sprintf('PHP %s • %s', $phpVersion, strtoupper((string) $sapi)),
    ],
    [
        'label' => 'PDO MySQL',
        'status' => $pdoStatus['ok']
            ? ['label' => 'Terkoneksi', 'variant' => 'success']
            : ['label' => 'Periksa', 'variant' => 'danger'],
        'description' => $pdoStatus['message'],
    ],
];

if ($opcacheStatus['enabled']) {
    $memory = $opcacheStatus['memory'];
    $memorySummary = $memory
        ? sprintf(
            'Used %s • Free %s • Buffer %s',
            $formatBytes($memory['used'] ?? null) ?? '—',
            $formatBytes($memory['free'] ?? null) ?? '—',
            $formatBytes($memory['buffer'] ?? null) ?? '—'
        )
        : 'Ready';

    if ($opcacheStatus['jit']) {
        $memorySummary .= ' • JIT aktif';
    } else {
        $memorySummary .= ' • JIT nonaktif';
    }

    $services[] = [
        'label' => 'OPcache',
        'status' => ['label' => 'Aktif', 'variant' => 'success'],
        'description' => $memorySummary,
    ];
} else {
    $services[] = [
        'label' => 'OPcache',
        'status' => ['label' => 'Nonaktif', 'variant' => 'warning'],
        'description' => 'Aktifkan OPcache agar performa produksi lebih baik.',
    ];
}

$services[] = [
    'label' => 'Socket MariaDB',
    'status' => $statusBadge($socketStatus),
    'description' => $socketMessage,
    'path' => $dbSocket !== '' ? $formatPath($dbSocket) : null,
];

$stackConfiguration = [
    [
        'label' => 'Stack Home',
        'value' => $formatPath($stackHome),
        'code' => true,
    ],
    [
        'label' => 'Webroot',
        'value' => $formatPath($stackWebroot),
        'code' => true,
    ],
    [
        'label' => 'php.ini',
        'value' => $formatPath($phpIniPath),
        'code' => true,
    ],
    [
        'label' => 'Tambahan php.ini',
        'value' => $additionalIni ? htmlspecialchars($additionalIni, ENT_QUOTES) : 'Tidak ada file tambahan',
        'code' => (bool) $additionalIni,
    ],
];

$createUserSql = <<<SQL
CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
CREATE USER 'dev'@'127.0.0.1' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL;

$checklistItems = [
    'Jalankan <code>./scripts/ferroctl status</code> sebelum mulai mengerjakan proyek.',
    sprintf(
        'Letakkan situs di <code class="fs-path">%s/sites</code> dan kelola virtual host via aplikasi.',
        $formatPath($stackWebroot)
    ),
    'Gunakan Adminer untuk membuat database atau user tambahan sesuai kebutuhan.',
];
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>FerroSilicon Stack</title>
    <link rel="stylesheet" href="/assets/style.css">
</head>
<body class="fs-body">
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
                <h1>Selamat datang di FerroSilicon.</h1>
                <p>Halaman ini menampilkan status layanan utama dan konfigurasi penting stack lokal Anda. Gunakan tombol berikut untuk mengelola basis data, memeriksa situs, dan membuka dokumentasi.</p>
                <div class="fs-hero-actions">
                    <?php foreach ($heroActions as $action): ?>
                        <a
                            class="fs-button <?= $action['style'] === 'primary' ? 'fs-button--primary' : 'fs-button--secondary' ?>"
                            href="<?= htmlspecialchars($action['href'], ENT_QUOTES) ?>"
                            <?php if (!empty($action['target'])): ?>
                                target="<?= htmlspecialchars($action['target'], ENT_QUOTES) ?>" rel="noopener"
                            <?php endif; ?>
                        >
                            <?= htmlspecialchars($action['label'], ENT_QUOTES) ?>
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
                <h3>Ringkasan Stack</h3>
                <dl class="fs-metric-list">
                    <?php foreach ($heroStats as $stat): ?>
                        <div class="fs-metric">
                            <dt><?= htmlspecialchars($stat['label'], ENT_QUOTES) ?></dt>
                            <dd>
                                <?php if (!empty($stat['code'])): ?>
                                    <code class="fs-path"><?= $stat['value'] ?></code>
                                <?php else: ?>
                                    <?= htmlspecialchars((string) $stat['value'], ENT_QUOTES) ?>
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
            <h2>Status &amp; Konfigurasi</h2>
            <div class="fs-card-grid">
                <article class="fs-card">
                    <h3>Status Layanan</h3>
                    <ul class="fs-service-list">
                        <?php foreach ($services as $service): ?>
                            <li class="fs-service-item">
                                <div class="fs-service-header">
                                    <strong><?= htmlspecialchars($service['label'], ENT_QUOTES) ?></strong>
                                    <?php if (!empty($service['status'])): ?>
                                        <span class="fs-status-badge <?= htmlspecialchars($service['status']['variant'], ENT_QUOTES) ?>">
                                            <?= htmlspecialchars($service['status']['label'], ENT_QUOTES) ?>
                                        </span>
                                    <?php endif; ?>
                                </div>
                                <?php if (!empty($service['description'])): ?>
                                    <p class="fs-service-description"><?= htmlspecialchars($service['description'], ENT_QUOTES) ?></p>
                                <?php endif; ?>
                                <?php if (!empty($service['path'])): ?>
                                    <code class="fs-path"><?= $service['path'] ?></code>
                                <?php endif; ?>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                </article>

                <article class="fs-card">
                    <h3>Direktori &amp; Konfigurasi</h3>
                    <dl class="fs-definition-list">
                        <?php foreach ($stackConfiguration as $entry): ?>
                            <div class="fs-definition-item">
                                <dt><?= htmlspecialchars($entry['label'], ENT_QUOTES) ?></dt>
                                <dd>
                                    <?php if (!empty($entry['code'])): ?>
                                        <code class="fs-path"><?= $entry['value'] ?></code>
                                    <?php else: ?>
                                        <?= $entry['value'] ?>
                                    <?php endif; ?>
                                </dd>
                            </div>
                        <?php endforeach; ?>
                    </dl>
                </article>

                <article class="fs-card">
                    <h3>Kredensial Dev</h3>
                    <dl class="fs-credentials">
                        <div class="fs-credential-row">
                            <dt>Server</dt>
                            <dd>
                                <code>127.0.0.1</code>
                                <span class="fs-divider">/</span>
                                <code>localhost</code>
                            </dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Port</dt>
                            <dd><code><?= htmlspecialchars($stackDbPort, ENT_QUOTES) ?></code></dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Username</dt>
                            <dd><code>dev</code></dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Password</dt>
                            <dd><code>dev</code></dd>
                        </div>
                    </dl>
                    <p class="fs-card-note">Perlu membuat ulang user <code>dev</code>? Salin skrip berikut ke terminal:</p>
                    <pre class="fs-terminal"><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
                </article>

                <article class="fs-card">
                    <h3>Langkah Selanjutnya</h3>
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
</body>
</html>
