<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate');
header('Pragma: no-cache');
header('Expires: 0');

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
$stackDbPort = getenv('STACK_DB_PORT') ?: '3306';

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
        'label' => 'Dashboard Stack',
        'href' => '/',
        'style' => 'secondary',
    ],
    [
        'label' => 'Buka Adminer',
        'href' => $directAdminer,
        'target' => '_blank',
        'style' => 'primary',
    ],
    [
        'label' => 'Unduh Adminer',
        'href' => $adminerPath,
        'target' => '_blank',
        'style' => 'secondary',
    ],
    [
        'label' => 'Dokumentasi',
        'href' => 'https://github.com/masferro',
        'target' => '_blank',
        'style' => 'secondary',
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
    <link rel="stylesheet" href="/adminer/adminer.css">
</head>
<body class="adminer-classic">
<header class="adminer-topbar">
    <div class="topbar-inner">
        <div class="adminer-brand">
            <span class="adminer-brand-mark">DB</span>
            <span>FerroSilicon Stack</span>
        </div>
    </div>
</header>

<main class="adminer-main">
    <section class="adminer-hero">
        <div class="hero-text">
            <h1>Pusat kendali Adminer FerroSilicon</h1>
            <p>Gunakan halaman ini untuk memastikan koneksi MariaDB siap sebelum membuka Adminer. Kami rangkum status socket, kredensial default, serta skrip pemulihan favorit Anda.</p>
            <div class="hero-actions">
                <?php foreach ($heroActions as $action): ?>
                    <a class="hero-btn <?= $action['style'] === 'primary' ? 'primary' : 'secondary' ?>" href="<?= htmlspecialchars($action['href'], ENT_QUOTES) ?>" <?php if (!empty($action['target'])): ?>target="<?= htmlspecialchars($action['target'], ENT_QUOTES) ?>" rel="noopener"<?php endif; ?>><?= htmlspecialchars($action['label'], ENT_QUOTES) ?></a>
                <?php endforeach; ?>
            </div>
        </div>
        <aside class="hero-summary">
            <h3>Status Cepat</h3>
            <dl>
                <?php foreach ($heroStats as $stat): ?>
                    <div>
                        <dt><?= htmlspecialchars($stat['label'], ENT_QUOTES) ?></dt>
                        <dd>
                            <?php if (!empty($stat['code'])): ?>
                                <code><?= $stat['value'] ?></code>
                            <?php else: ?>
                                <?= htmlspecialchars($stat['value'], ENT_QUOTES) ?>
                            <?php endif; ?>
                            <?php if (!empty($stat['note'])): ?>
                                <small><?= htmlspecialchars($stat['note'], ENT_QUOTES) ?></small>
                            <?php endif; ?>
                        </dd>
                    </div>
                <?php endforeach; ?>
            </dl>
        </aside>
    </section>

    <section class="adminer-section">
        <h2>Lingkungan MariaDB</h2>
        <div class="adminer-grid">
            <article class="adminer-card">
                <h3>Status Database</h3>
                <p><?= htmlspecialchars($databaseSummary, ENT_QUOTES) ?></p>
                <?php if (!empty($featuredDatabases)): ?>
                    <ul>
                        <?php foreach ($featuredDatabases as $dbName): ?>
                            <li><code><?= $h($dbName) ?></code></li>
                        <?php endforeach; ?>
                        <?php if ($databaseCount > count($featuredDatabases)): ?>
                            <li>+<?= $databaseCount - count($featuredDatabases) ?> database lain tercatat.</li>
                        <?php endif; ?>
                    </ul>
                <?php else: ?>
                    <ul>
                        <li>Buat database baru melalui menu <strong>Create database</strong> di Adminer.</li>
                        <li>Gunakan skrip CLI untuk otomatisasi jika diperlukan.</li>
                    </ul>
                <?php endif; ?>
            </article>

            <article class="adminer-card">
                <h3>Kredensial Default</h3>
                <table>
                    <tr><td>Server</td><td><code><?= $defaultServer ?></code> / <code>localhost</code></td></tr>
                    <tr><td>Port</td><td><code><?= htmlspecialchars($stackDbPort, ENT_QUOTES) ?></code></td></tr>
                    <tr><td>Username</td><td><code><?= $defaultUser ?></code></td></tr>
                    <tr><td>Password</td><td><code><?= $defaultPassword ?></code></td></tr>
                    <tr><td>Socket</td><td><code class="path"><?= $formatPath($dbSocket) ?></code></td></tr>
                </table>
            </article>

            <article class="adminer-card">
                <h3>Pemeriksaan Singkat</h3>
                <ul>
                    <?php foreach ($checklistItems as $item): ?>
                        <li><?= $item ?></li>
                    <?php endforeach; ?>
                </ul>
            </article>
        </div>
    </section>

    <section class="adminer-section">
        <h2>Perintah Cepat</h2>
        <div class="adminer-grid">
            <?php foreach ($quickCommands as $command): ?>
                <article class="terminal-card">
                    <header><?= $h($command['label']) ?></header>
                    <pre><code><?= $h($command['command']) ?></code></pre>
                </article>
            <?php endforeach; ?>
        </div>
    </section>

    <section class="adminer-section" id="recovery">
        <h2>Skrip Pemulihan User dev</h2>
        <article class="terminal-card">
            <header>Recovery Script</header>
            <pre><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
        </article>
        <p class="note">Cadangkan hasil dump ke <code class="path"><?= $formatPath($backupFolder) ?></code>, misalnya <code><?= $h($backupExampleName) ?></code>.</p>
    </section>
</main>

<footer class="adminer-footer">
    FerroSilicon • <?= date('Y') ?> • Bantuan Adminer untuk tim pengembang lokal
</footer>
</body>
</html>
