<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');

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

$stackDbPort = getenv('STACK_DB_PORT') ?: '3306';
$dsn = sprintf('mysql:host=127.0.0.1;port=%s;dbname=', $stackDbPort);
$pdoStatus = [
    'ok' => false,
    'message' => 'Connection not attempted.',
];

try {
    $pdo = new PDO($dsn, 'dev', 'dev', [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_TIMEOUT => 3,
    ]);
    $pdoStatus['ok'] = true;
    $pdoStatus['message'] = 'Connected using PDO with credentials dev/dev.';
} catch (Throwable $e) {
    $pdoStatus['message'] = 'Connection failed: ' . $e->getMessage();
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

$badge = static function (string $label, string $type = ''): string {
    $class = trim('badge ' . $type);
    return sprintf('<span class="%s">%s</span>', $class, htmlspecialchars($label, ENT_QUOTES));
};

$h = static function (?string $value): string {
    return htmlspecialchars((string) $value, ENT_QUOTES);
};

$homeDir = rtrim((string) ($_SERVER['HOME'] ?? getenv('HOME') ?? ''), '/');
$stackHome = getenv('STACK_HOME') ?: ($homeDir ? $homeDir . '/.ferrosilicon' : '~/.ferrosilicon');
$httpPort = getenv('STACK_HTTP_PORT') ?: '8080';
$httpsPort = getenv('STACK_HTTPS_PORT') ?: '8443';
$dbSocket = getenv('STACK_DB_SOCKET') ?: ($stackHome . '/var/run/mariadb.sock');
$defaultDomain = getenv('STACK_DEFAULT_DOMAIN') ?: 'local.dev';
$helperUrl = sprintf('https://127.0.0.1:%s/adminer/', $httpsPort);
$adminerUrl = sprintf('https://127.0.0.1:%s/adminer/adminer.php', $httpsPort);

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

$services = [
    [
        'title' => 'PHP Runtime',
        'status' => $badge('Online', 'success'),
        'details' => sprintf('PHP %s • %s', $h($phpVersion), $h(strtoupper($sapi))),
    ],
    [
        'title' => 'PDO MySQL',
        'status' => $badge($pdoStatus['ok'] ? 'Connected' : 'Check', $pdoStatus['ok'] ? 'success' : 'warning'),
        'details' => $h($pdoStatus['message']),
    ],
];

if ($opcacheStatus['enabled']) {
    $memory = $opcacheStatus['memory'];
    $services[] = [
        'title' => 'OPcache',
        'status' => $badge('Enabled', 'success'),
        'details' => $memory
            ? sprintf('Used %s • Free %s • Buffer %s',
                $formatBytes($memory['used'] ?? null) ?? '—',
                $formatBytes($memory['free'] ?? null) ?? '—',
                $formatBytes($memory['buffer'] ?? null) ?? '—'
            )
            : 'Ready',
    ];
} else {
    $services[] = [
        'title' => 'OPcache',
        'status' => $badge('Disabled', 'warning'),
        'details' => 'Aktifkan untuk performa optimal produksi.',
    ];
}

$nextSteps = [
    'Jalankan <code>./scripts/ferroctl status</code> sebelum mulai mengerjakan proyek.',
    'Letakkan situs di ' . $h($stackHome) . '/var/www/sites dan kelola virtual host via aplikasi.',
    'Gunakan Adminer untuk membuat database atau user tambahan.',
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
        'label' => 'MariaDB Socket',
        'value' => $formatPath($dbSocket),
        'code' => true,
    ],
];
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>FerroSilicon Stack</title>
    <link rel="stylesheet" href="/assets/style.css">
</head>
<body>
<header class="site-header">
    <div class="container">
        <div class="brand">
            <div class="brand-badge">FS</div>
            <span>FerroSilicon Stack</span>
        </div>
    </div>
</header>

<main>
    <section class="hero">
        <div class="container">
            <div class="hero-intro">
                <h1>Selamat datang di FerroSilicon.</h1>
                <p>Stack lokal siap pakai berisi Nginx, PHP-FPM, dan MariaDB untuk Apple Silicon. Gunakan panel ini sebagai pintu utama untuk memeriksa status layanan, menemukan file penting, serta mengakses Adminer.</p>

                <div class="hero-actions">
                    <a class="btn btn-primary" href="<?= $helperUrl ?>" target="_blank" rel="noopener">Adminer Helper</a>
                    <a class="btn btn-secondary" href="<?= $adminerUrl ?>" target="_blank" rel="noopener">Buka Adminer</a>
                    <a class="btn btn-secondary" href="https://<?= $h($defaultDomain) ?>:<?= $h($httpsPort) ?>" target="_blank" rel="noopener">Preview Situs</a>
                    <a class="btn btn-secondary" href="https://github.com/masferro" target="_blank" rel="noopener">Dokumentasi</a>
                </div>

                <ul class="info-list">
                    <li>Gunakan tombol di atas untuk memeriksa database atau mengelola stack.</li>
                    <li>FAQ dan panduan konfigurasi tersedia di repositori GitHub Ferro.</li>
                </ul>
            </div>

            <aside class="summary">
                <h2>Ringkasan Stack</h2>
                <ul class="summary-list">
                    <?php foreach ($heroStats as $stat): ?>
                        <li class="summary-item">
                            <span class="summary-label"><?= htmlspecialchars($stat['label'], ENT_QUOTES) ?></span>
                            <?php if (!empty($stat['code'])): ?>
                                <span class="summary-value"><code class="path"><?= $stat['value'] ?></code></span>
                            <?php else: ?>
                                <span class="summary-value"><?= htmlspecialchars($stat['value'], ENT_QUOTES) ?></span>
                            <?php endif; ?>
                        </li>
                    <?php endforeach; ?>
                </ul>
            </aside>
        </div>
    </section>

    <section class="section">
        <div class="container">
            <h2>Ringkasan Stack</h2>
            <div class="panel-grid">
                <div class="panel">
                    <h3>Layanan Utama</h3>
                    <ul class="info-list">
                        <?php foreach ($services as $service): ?>
                            <li><strong><?= htmlspecialchars($service['title'], ENT_QUOTES) ?></strong> — <?= strip_tags($service['details'], '<code>') ?></li>
                        <?php endforeach; ?>
                    </ul>
                </div>

                <div class="panel">
                    <h3>Direktori & Konfigurasi</h3>
                    <table class="table">
                        <tr><td>Stack Home</td><td><code class="path"><?= $formatPath($stackHome) ?></code></td></tr>
                        <tr><td>Webroot</td><td><code class="path"><?= $formatPath($stackHome . '/var/www') ?></code></td></tr>
                        <tr><td>php.ini</td><td><code class="path"><?= $loadedIni ? $formatPath($loadedIni) : 'N/A' ?></code></td></tr>
                        <tr><td>Socket MariaDB</td><td><code class="path"><?= $formatPath($dbSocket) ?></code></td></tr>
                    </table>
                </div>

                <div class="panel">
                    <h3>Kredensial Dev</h3>
                    <table class="table">
                        <tr><td>Server</td><td><code>127.0.0.1</code> / <code>localhost</code></td></tr>
                        <tr><td>Port</td><td><code><?= htmlspecialchars($stackDbPort, ENT_QUOTES) ?></code></td></tr>
                        <tr><td>Username</td><td><code>dev</code></td></tr>
                        <tr><td>Password</td><td><code>dev</code></td></tr>
                    </table>
                    <p>Jika perlu membuat ulang user <code>dev</code>, jalankan skrip berikut di terminal:</p>
                    <pre><code>CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
CREATE USER 'dev'@'127.0.0.1' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;</code></pre>
                </div>

                <div class="panel">
                    <h3>Langkah Selanjutnya</h3>
                    <ul class="list-plain">
                        <?php foreach ($nextSteps as $step): ?>
                            <li><?= $step ?></li>
                        <?php endforeach; ?>
                    </ul>
                </div>
            </div>
        </div>
    </section>
</main>

<footer class="site-footer">
    FerroSilicon • <?= date('Y') ?> • Lingkungan pengembangan untuk Apple Silicon
</footer>
</body>
</html>
