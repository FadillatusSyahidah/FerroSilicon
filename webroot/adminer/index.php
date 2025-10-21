<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');

$httpsPort = getenv('STACK_HTTPS_PORT') ?: '8443';
$homeDir = rtrim((string) ($_SERVER['HOME'] ?? getenv('HOME') ?? ''), '/');
$defaultStack = $homeDir ? $homeDir . '/.ferrosilicon' : '~/.ferrosilicon';
$stackHomeEnv = rtrim((string) getenv('STACK_HOME'), '/');
$stackHome = $stackHomeEnv !== '' ? $stackHomeEnv : $defaultStack;
$dbSocket = getenv('STACK_DB_SOCKET') ?: ($stackHome . '/var/run/mariadb.sock');
$defaultUser = 'dev';
$defaultPassword = 'dev';
$defaultServer = '127.0.0.1';
$adminerFilename = getenv('STACK_ADMINER_FILENAME') ?: 'adminer.php';
$adminerPath = sprintf('https://127.0.0.1:%s/adminer/%s', $httpsPort, rawurlencode($adminerFilename));
$directAdminer = sprintf('https://127.0.0.1:%s/adminer/adminer.php', $httpsPort);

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

$connectionHeadline = match ($connectionStatus) {
    'success' => 'Siap Bekerja',
    'danger' => 'Butuh Perhatian',
    default => 'Perlu Pengecekan',
};

$socketBadgeLabel = $socketStatus === 'success' ? 'Tersedia' : 'Periksa';
$connectionBadgeLabel = $connectionStatus === 'success' ? 'Terkoneksi' : 'Periksa';

$createUserSql = <<<SQL
CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
CREATE USER 'dev'@'127.0.0.1' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL;

$badge = static function (string $label, string $type = ''): string {
    return sprintf('<span class="badge %s">%s</span>', $type, htmlspecialchars($label, ENT_QUOTES));
};

$h = static function (?string $value): string {
    return htmlspecialchars((string) $value, ENT_QUOTES);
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

$checklistItems = [
    'Pastikan layanan stack berjalan: <code>./scripts/ferroctl status</code> harus menampilkan MariaDB aktif.',
    'Masuk menggunakan kredensial default di bawah, lalu buat database atau user tambahan sesuai kebutuhan.',
    'Aktifkan SSL verifikasi sendiri jika browser memberi peringatan pada domain lokal Anda.',
    'Simpan skrip pemulihan user dev untuk berjaga jika kredensial berubah.',
];

$quickCommands = [
    [
        'label' => 'Masuk ke MariaDB via CLI',
        'command' => sprintf('mariadb -u %s -p%s -S "%s"', $defaultUser, $defaultPassword, $dbSocket),
    ],
    [
        'label' => 'Daftar database yang tersedia',
        'command' => 'SHOW DATABASES;',
    ],
    [
        'label' => 'Backup semua database dev',
        'command' => sprintf('mariadb-dump -u %s -p%s -S "%s" --all-databases > ~/backup-dev.sql', $defaultUser, $defaultPassword, $dbSocket),
    ],
];

$helperTips = [
    'Gunakan menu <strong>Design</strong> di Adminer untuk memodifikasi struktur tabel secara visual.',
    'Fitur <strong>History</strong> menyimpan query favorit Anda, cocok untuk operasi berulang.',
    'Kolom <strong>Display</strong> pada Adminer memudahkan preview data utama saat browsing tabel.',
];

$systemDatabases = [
    'information_schema',
    'performance_schema',
    'mysql',
    'sys',
];
$databaseNames = [];
$databaseVersion = null;

if ($socketStatus === 'success' && $connectionStatus === 'success') {
    mysqli_report(MYSQLI_REPORT_OFF);
    $databaseLink = @mysqli_connect($defaultServer, $defaultUser, $defaultPassword, '', 0, $dbSocket);
    if ($databaseLink instanceof mysqli) {
        $databaseVersion = mysqli_get_server_info($databaseLink) ?: null;
        $result = @mysqli_query($databaseLink, 'SHOW DATABASES');
        if ($result instanceof mysqli_result) {
            while ($row = mysqli_fetch_row($result)) {
                $candidate = (string) ($row[0] ?? '');
                if ($candidate !== '' && !in_array($candidate, $systemDatabases, true)) {
                    $databaseNames[] = $candidate;
                }
            }
            mysqli_free_result($result);
        }
        mysqli_close($databaseLink);
    }
}

$databaseCount = count($databaseNames);
$featuredDatabases = array_slice($databaseNames, 0, 6);

$databaseSummary = $databaseCount > 0
    ? sprintf('%d database kustom siap digunakan.', $databaseCount)
    : 'Belum ada database kustom. Mulai dari Adminer atau CLI.';

$heroActions = [
    [
        'label' => 'Buka Adminer',
        'href' => $directAdminer,
        'target' => '_blank',
        'class' => 'btn-primary',
    ],
    [
        'label' => 'Unduh Adminer',
        'href' => $adminerPath,
        'target' => '_blank',
        'class' => 'btn-secondary',
    ],
    [
        'label' => 'Ke Skrip Recovery',
        'href' => '#recovery',
        'class' => 'btn-secondary',
    ],
];

$heroStats = [
    [
        'label' => 'Status Socket',
        'value' => $formatPath($dbSocket),
        'code' => true,
        'note' => $socketMessage,
    ],
    [
        'label' => 'Uji Koneksi',
        'value' => $connectionHeadline,
        'note' => $connectionMessage,
    ],
    [
        'label' => 'Default Login',
        'value' => sprintf('%s / %s', $defaultUser, $defaultPassword),
    ],
    [
        'label' => 'Versi MariaDB',
        'value' => $databaseVersion ? $databaseVersion : 'Belum terdeteksi',
    ],
];

$backupFolder = $stackHome . '/var/backups';
$backupExampleName = date('Ymd') . '-project.sql';
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Adminer Helper</title>
    <link rel="stylesheet" href="/assets/style.css">
</head>
<body>
<header class="site-header">
    <div class="container">
        <div class="brand">
            <div class="brand-badge">DB</div>
            <span>Adminer Helper</span>
        </div>
    </div>
</header>

<main>
    <section class="hero">
        <div class="container">
            <div class="hero-intro">
                <h1>Pendamping Adminer untuk FerroSilicon.</h1>
                <p>Pastikan MariaDB siap sebelum membuka Adminer. Panel ini menyorot status socket, kredensial default, dan skrip pemulihan yang sering dibutuhkan.</p>

                <div class="hero-actions">
                    <?php foreach ($heroActions as $action): ?>
                        <a class="btn <?= $action['class'] ?>" href="<?= htmlspecialchars($action['href'], ENT_QUOTES) ?>" <?php if (!empty($action['target'])): ?>target="<?= htmlspecialchars($action['target'], ENT_QUOTES) ?>" rel="noopener"<?php endif; ?>><?= htmlspecialchars($action['label'], ENT_QUOTES) ?></a>
                    <?php endforeach; ?>
                </div>

                <ul class="info-list">
                    <li>Gunakan tindakan di atas untuk membuka Adminer atau mengunduh skrip terbaru.</li>
                    <li>Jika kredensial berubah, lompat ke bagian pemulihan di bawah.</li>
                </ul>
            </div>

            <aside class="summary">
                <h2>Status Cepat</h2>
                <ul class="summary-list">
                    <?php foreach ($heroStats as $stat): ?>
                        <li class="summary-item">
                            <span class="summary-label"><?= htmlspecialchars($stat['label'], ENT_QUOTES) ?></span>
                            <?php if (!empty($stat['code'])): ?>
                                <span class="summary-value"><code class="path"><?= $stat['value'] ?></code></span>
                            <?php else: ?>
                                <span class="summary-value"><?= htmlspecialchars($stat['value'], ENT_QUOTES) ?></span>
                            <?php endif; ?>
                            <?php if (!empty($stat['note'])): ?>
                                <span class="summary-note"><?= htmlspecialchars($stat['note'], ENT_QUOTES) ?></span>
                            <?php endif; ?>
                        </li>
                    <?php endforeach; ?>
                </ul>
            </aside>
        </div>
    </section>

    <section class="section">
        <div class="container">
            <h2>Database & Koneksi</h2>
            <div class="panel-grid">
                <div class="panel">
                    <h3>Status Database</h3>
                    <p><?= htmlspecialchars($databaseSummary, ENT_QUOTES) ?></p>
                    <?php if (!empty($featuredDatabases)): ?>
                        <ul class="list-plain">
                            <?php foreach ($featuredDatabases as $dbName): ?>
                                <li><code><?= $h($dbName) ?></code></li>
                            <?php endforeach; ?>
                        </ul>
                        <?php if ($databaseCount > count($featuredDatabases)): ?>
                            <p>+<?= $databaseCount - count($featuredDatabases) ?> database lainnya tercatat.</p>
                        <?php endif; ?>
                    <?php else: ?>
                        <ul class="list-plain">
                            <li>Buat database baru melalui Adminer &gt; Create database.</li>
                            <li>Pertimbangkan skrip dump otomatis untuk proyek besar.</li>
                        </ul>
                    <?php endif; ?>
                </div>

                <div class="panel">
                    <h3>Detail MariaDB</h3>
                    <table class="table">
                        <tr><td>Server</td><td><code><?= $defaultServer ?></code></td></tr>
                        <tr><td>Username</td><td><code><?= $defaultUser ?></code></td></tr>
                        <tr><td>Password</td><td><code><?= $defaultPassword ?></code></td></tr>
                        <tr><td>Socket</td><td><code class="path"><?= $formatPath($dbSocket) ?></code></td></tr>
                        <tr><td>Versi</td><td><?= $databaseVersion ? $h($databaseVersion) : 'Belum terdeteksi' ?></td></tr>
                    </table>
                </div>

                <div class="panel" id="quick-guides">
                    <h3>Pemeriksaan Singkat</h3>
                    <ul class="list-plain">
                        <?php foreach ($checklistItems as $item): ?>
                            <li><?= $item ?></li>
                        <?php endforeach; ?>
                    </ul>
                </div>
            </div>
        </div>
    </section>

    <section class="section">
        <div class="container">
            <h2>Panduan & Skrip</h2>
            <div class="panel-grid">
                <div class="panel">
                    <h3>Perintah Cepat</h3>
                    <ul class="command-list">
                        <?php foreach ($quickCommands as $command): ?>
                            <li class="command-item">
                                <strong><?= $h($command['label']) ?></strong>
                                <code><?= $h($command['command']) ?></code>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                </div>

                <div class="panel" id="support">
                    <h3>Tips Menggunakan Adminer</h3>
                    <ul class="list-plain">
                        <?php foreach ($helperTips as $tip): ?>
                            <li><?= $tip ?></li>
                        <?php endforeach; ?>
                    </ul>
                </div>

                <div class="panel" id="recovery">
                    <h3>Skrip Pemulihan User dev</h3>
                    <p>Tempelkan skrip berikut di terminal root jika kredensial <code>dev/dev</code> berubah.</p>
                    <pre><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
                    <p>Cadangkan hasil dump ke <code class="path"><?= $formatPath($backupFolder) ?></code>, misalnya <code><?= $h($backupExampleName) ?></code>.</p>
                </div>
            </div>
        </div>
    </section>
</main>

<footer class="site-footer">
    FerroSilicon • <?= date('Y') ?> • Adminer helper dashboard
</footer>
</body>
</html>
