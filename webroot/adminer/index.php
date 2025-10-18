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

$socketStatus = 'unknown';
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
    $connectionMessage = sprintf('Socket %s tidak ditemukan. Pastikan MariaDB berjalan.', htmlspecialchars($dbSocket, ENT_QUOTES));
}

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

<section class="hero">
    <h1>Kelola MariaDB Anda dengan Adminer.</h1>
    <p>Gunakan ringkasan ini untuk memastikan koneksi siap sebelum membuka Adminer. Kami juga sertakan kredensial default serta skrip untuk membuat ulang user pengembangan.</p>
</section>

<div class="main-grid">
    <div class="cards">
        <div class="card">
            <h2>Status Socket</h2>
            <p><?= $badge($socketStatus === 'success' ? 'Available' : 'Check', $socketStatus) ?></p>
            <p><code class="path"><?= $formatPath($dbSocket) ?></code></p>
        </div>
        <div class="card">
            <h2>Uji Koneksi</h2>
            <p><?= $badge($connectionStatus === 'success' ? 'Connected' : 'Check', $connectionStatus) ?></p>
            <p><?= $h($connectionMessage) ?></p>
        </div>
        <div class="card">
            <h2>Kredensial Default</h2>
            <table class="table">
                <tr><td>Server</td><td><code><?= $defaultServer ?></code></td></tr>
                <tr><td>Username</td><td><code><?= $defaultUser ?></code></td></tr>
                <tr><td>Password</td><td><code><?= $defaultPassword ?></code></td></tr>
                <tr><td>Socket</td><td><code><?= $h($dbSocket) ?></code></td></tr>
            </table>
        </div>
    </div>

    <div class="card">
        <h2>Langkah Selanjutnya</h2>
        <div class="actions" style="display:flex;gap:12px;flex-wrap:wrap;margin-bottom:16px;">
            <a class="btn" href="<?= $directAdminer ?>" target="_blank" rel="noopener">Masuk ke Adminer</a>
            <a class="btn secondary" href="<?= $adminerPath ?>" target="_blank" rel="noopener">Unduh Adminer</a>
        </div>
        <ul class="ticks">
            <li>Masuk dengan server <code>127.0.0.1</code>, user <code>dev</code>, password <code>dev</code>.</li>
            <li>Jika koneksi gagal, jalankan skrip SQL di bawah atau periksa socket.</li>
            <li>Buat database baru langsung dari Adminer atau CLI <code>mariadb</code>.</li>
        </ul>
    </div>

    <div class="card">
        <h2>Skrip Pemulihan User Dev</h2>
        <pre><code><?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?></code></pre>
        <p>Jalankan perintah di atas dengan:</p>
        <pre><code>sudo mariadb -u root -S ~/.ferrosilicon/var/run/mariadb.sock &lt;&lt;'SQL'
<?= htmlspecialchars($createUserSql, ENT_NOQUOTES) ?>
SQL</code></pre>
    </div>
</div>

<footer class="footer">
    FerroSilicon • <?= date('Y') ?> • Adminer helper dashboard
</footer>
</body>
</html>
