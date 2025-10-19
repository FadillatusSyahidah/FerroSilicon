<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');

$httpsPort = getenv('STACK_HTTPS_PORT') ?: '8443';
$homeDir = rtrim((string) ($_SERVER['HOME'] ?? getenv('HOME') ?? ''), '/');
$defaultStack = $homeDir ? $homeDir . '/.ferrosilicon' : '~/.ferrosilicon';
$dbSocket = getenv('STACK_DB_SOCKET') ?: ($defaultStack . '/var/run/mariadb.sock');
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
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Adminer Helper</title>
    <link rel="stylesheet" href="/assets/style.css">
</head>
<body>
<nav class="navbar">
    <div class="brand">
        <div class="logo">DB</div>
        <span>Adminer Helper</span>
    </div>
    <div class="nav-actions">
        <a class="btn secondary" href="/">Kembali ke Dashboard</a>
        <a class="btn" href="<?= $directAdminer ?>" target="_blank" rel="noopener">Buka Adminer</a>
    </div>
</nav>

<section class="hero hero-adminer">
    <div class="hero-content">
        <span class="eyebrow">Database Toolkit</span>
        <h1>Kelola MariaDB senyaman panel XAMPP.</h1>
        <p>Semua pemeriksaan penting, kredensial, dan panduan singkat kami satukan agar Anda bisa langsung fokus ke data. Tidak perlu lagi menebak-nebak status layanan sebelum membuka Adminer.</p>
        <div class="hero-actions">
            <a class="btn" href="<?= $directAdminer ?>" target="_blank" rel="noopener">Masuk ke Adminer</a>
            <a class="btn secondary" href="<?= $adminerPath ?>" target="_blank" rel="noopener">Unduh Adminer</a>
        </div>
        <div class="hero-meta">
            <div class="meta-card">
                <span class="meta-label">Status Socket</span>
                <div class="meta-value"><?= $badge($socketBadgeLabel, $socketStatus) ?></div>
                <code class="path meta-em"><?= $formatPath($dbSocket) ?></code>
                <span class="meta-note"><?= $h($socketMessage) ?></span>
            </div>
            <div class="meta-card">
                <span class="meta-label">Login Default</span>
                <div class="meta-value"><code><?= $defaultUser ?></code> / <code><?= $defaultPassword ?></code></div>
                <span class="meta-note">Server <?= $defaultServer ?> &bull; Socket siap pakai</span>
            </div>
            <div class="meta-card">
                <span class="meta-label">Akses Via HTTPS</span>
                <div class="meta-value"><code>https://127.0.0.1:<?= $httpsPort ?>/adminer/</code></div>
                <span class="meta-note">Gunakan browser favorit, abaikan peringatan sertifikat lokal.</span>
            </div>
        </div>
    </div>
    <div class="hero-visual" aria-hidden="true">
        <div class="visual-glow"></div>
        <div class="visual-card">
            <span class="chip"><?= $badge($connectionBadgeLabel, $connectionStatus) ?></span>
            <h3><?= $connectionHeadline ?></h3>
            <p><?= $h($connectionMessage) ?></p>
            <div class="visual-metrics">
                <div class="metric">
                    <span class="metric-label">User Aktif</span>
                    <code><?= $defaultUser ?></code>
                </div>
                <div class="metric">
                    <span class="metric-label">Socket</span>
                    <code><?= $formatPath($dbSocket) ?></code>
                </div>
            </div>
        </div>
    </div>
</section>

<main class="layout-grid">
    <section class="column primary">
        <div class="card status-card">
            <div class="card-header">
                <span class="eyebrow">Monitoring</span>
                <h2>Pemeriksaan Koneksi</h2>
                <p>Pastikan semua indikator berikut hijau sebelum melanjutkan ke manajemen database.</p>
            </div>
            <div class="status-grid">
                <div class="status-item">
                    <div class="status-head">
                        <span class="status-title">Socket MariaDB</span>
                        <?= $badge($socketBadgeLabel, $socketStatus) ?>
                    </div>
                    <p><?= $h($socketMessage) ?></p>
                    <code class="path"><?= $formatPath($dbSocket) ?></code>
                </div>
                <div class="status-item">
                    <div class="status-head">
                        <span class="status-title">Uji Koneksi</span>
                        <?= $badge($connectionBadgeLabel, $connectionStatus) ?>
                    </div>
                    <p><?= $h($connectionMessage) ?></p>
                    <p class="status-hint">Uji ulang setelah restart layanan atau perubahan kredensial.</p>
                </div>
            </div>
        </div>

        <div class="card credentials-card">
            <div class="card-header">
                <span class="eyebrow">Dasar</span>
                <h2>Kredensial & Rute</h2>
            </div>
            <div class="data-grid">
                <div class="data-item">
                    <span class="data-label">Server</span>
                    <code><?= $defaultServer ?></code>
                </div>
                <div class="data-item">
                    <span class="data-label">Username</span>
                    <code><?= $defaultUser ?></code>
                </div>
                <div class="data-item">
                    <span class="data-label">Password</span>
                    <code><?= $defaultPassword ?></code>
                </div>
                <div class="data-item">
                    <span class="data-label">Socket</span>
                    <code><?= $formatPath($dbSocket) ?></code>
                </div>
            </div>
        </div>

        <div class="card command-card">
            <div class="card-header">
                <span class="eyebrow">Shortcut</span>
                <h2>Perintah Cepat</h2>
                <p>Gunakan kumpulan perintah ini untuk pekerjaan harian tanpa harus mengingat sintaks.</p>
            </div>
            <ul class="command-list">
                <?php foreach ($quickCommands as $command): ?>
                    <li>
                        <span class="command-label"><?= $h($command['label']) ?></span>
                        <code><?= $h($command['command']) ?></code>
                    </li>
                <?php endforeach; ?>
            </ul>
        </div>
    </section>

    <section class="column secondary">
        <div class="card steps-card">
            <div class="card-header">
                <span class="eyebrow">Checklist</span>
                <h2>Panduan Singkat</h2>
            </div>
            <ol class="stepper">
                <?php foreach ($checklistItems as $item): ?>
                    <li><?= $item ?></li>
                <?php endforeach; ?>
            </ol>
        </div>

        <div class="card tips-card">
            <div class="card-header">
                <span class="eyebrow">Tips UX</span>
                <h2>Maksimalkan Adminer</h2>
            </div>
            <ul class="tips-list">
                <?php foreach ($helperTips as $tip): ?>
                    <li><?= $tip ?></li>
                <?php endforeach; ?>
            </ul>
        </div>

        <div class="card code-card">
            <div class="card-header">
                <span class="eyebrow">Recovery</span>
                <h2>Skrip Pemulihan User Dev</h2>
                <p>Tempelkan di terminal root bila kredensial dev/dev hilang.</p>
            </div>
            <pre><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
            <p class="code-hint">Jalankan sekaligus menggunakan:</p>
            <pre><code>sudo mariadb -u root -S ~/.ferrosilicon/var/run/mariadb.sock &lt;&lt;'SQL'
<?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?>
SQL</code></pre>
        </div>
    </section>
</main>

<footer class="footer">
    FerroSilicon • <?= date('Y') ?> • Adminer helper dashboard
</footer>
</body>
</html>
