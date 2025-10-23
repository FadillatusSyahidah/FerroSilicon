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
$helperUrl = sprintf('https://127.0.0.1:%s/adminer/', $httpsPort);
$phpInfoUrl = sprintf('https://127.0.0.1:%s/adminer/phpinfo.php', $httpsPort);
$directAdminer = sprintf('https://127.0.0.1:%s/adminer/%s', $httpsPort, rawurlencode($adminerFilename));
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
    'Gunakan panel ini untuk memantau status koneksi sebelum bekerja di Adminer.',
    'Adminer berjalan di bawah, klik tombol “Layar Penuh” bila ingin tampilan penuh.',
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
        'value' => $dbSocket !== '' ? $formatPath($dbSocket) : 'Tidak tersedia',
        'code' => $dbSocket !== '',
        'status' => $statusBadge($socketStatus),
    ],
    [
        'label' => 'Koneksi dev/dev',
        'value' => $connectionMessage,
        'status' => $statusBadge($connectionStatus),
    ],
];

$fpmModeLabel = stripos(PHP_SAPI, 'fpm') !== false ? 'FPM-FCGI' : strtoupper((string) PHP_SAPI);
$opcacheActive = extension_loaded('Zend OPcache') && filter_var(ini_get('opcache.enable'), FILTER_VALIDATE_BOOL);

$primaryServices = [
    [
        'label' => 'PHP Runtime',
        'value' => sprintf('PHP %s • %s', PHP_VERSION, $fpmModeLabel),
    ],
    [
        'label' => 'PDO MySQL',
        'value' => $connectionMessage,
    ],
    [
        'label' => 'OPcache',
        'value' => $opcacheActive ? 'Ready' : 'Nonaktif',
    ],
];

$adminerConfigTable = [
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
        'label' => 'Socket MariaDB',
        'value' => $dbSocket !== '' ? $formatPath($dbSocket) : 'Tidak tersedia',
        'code' => $dbSocket !== '',
    ],
];

$workflowTips = [
    'Gunakan kredensial dev/dev untuk eksplorasi, buat user baru sebelum deploy.',
    'Simpan skrip SQL penting di repositori proyek agar mudah didaur ulang.',
    'Aktifkan log query MariaDB saat debugging performa.',
];

?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Adminer Console</title>
    <link rel="stylesheet" href="/assets/style.css">
    <link rel="stylesheet" href="/adminer/fs-wrapper.css">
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
                <h1>Kelola database lewat Adminer.</h1>
                <p>Console ini membungkus Adminer dalam tampilan yang selaras dengan stack Ferro. Gunakan aksi di bawah untuk membuka Adminer penuh atau kembali ke ringkasan stack.</p>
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
            <h2>Ringkasan Stack</h2>
            <div class="fs-card-grid">
                <article class="fs-card">
                    <h3>Layanan Utama</h3>
                    <ul class="fs-service-list">
                        <?php foreach ($primaryServices as $service): ?>
                            <li>
                                <strong><?= htmlspecialchars($service['label'], ENT_QUOTES) ?></strong>
                                <span>— <?= htmlspecialchars($service['value'], ENT_QUOTES) ?></span>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                </article>

                <article class="fs-card">
                    <h3>Direktori &amp; Konfigurasi</h3>
                    <dl class="fs-definition-list">
                        <?php foreach ($adminerConfigTable as $entry): ?>
                            <div class="fs-definition-item">
                                <dt><?= htmlspecialchars($entry['label'], ENT_QUOTES) ?></dt>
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

                <article class="fs-card">
                    <h3>Kredensial Dev</h3>
                    <dl class="fs-credentials">
                        <div class="fs-credential-row">
                            <dt>Server</dt>
                            <dd>
                                <code><?= htmlspecialchars($defaultServer, ENT_QUOTES) ?></code>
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
                            <dd><code><?= htmlspecialchars($defaultUser, ENT_QUOTES) ?></code></dd>
                        </div>
                        <div class="fs-credential-row">
                            <dt>Password</dt>
                            <dd><code><?= htmlspecialchars($defaultPassword, ENT_QUOTES) ?></code></dd>
                        </div>
                    </dl>
                    <p class="fs-card-note">Jika perlu membuat ulang user <code>dev</code>, jalankan skrip berikut di terminal:</p>
                    <pre class="fs-terminal"><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
                </article>

                <article class="fs-card">
                    <h3>Tips Workflow</h3>
                    <ul class="fs-checklist">
                        <?php foreach ($workflowTips as $tip): ?>
                            <li><?= htmlspecialchars($tip, ENT_QUOTES) ?></li>
                        <?php endforeach; ?>
                    </ul>
                </article>
            </div>

            <div class="fs-embed" id="console">
                <iframe class="fs-embed-frame" src="<?= htmlspecialchars($directAdminer, ENT_QUOTES) ?>" title="Adminer"></iframe>
                <p class="fs-embed-note">Adminer dimuat dalam iframe. Jika menemui masalah tampilan, klik "PHPMyAdmin" untuk membuka di tab baru.</p>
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
