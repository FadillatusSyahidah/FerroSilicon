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
                'used' => $status['memory_usage']['used_memory'],
                'free' => $status['memory_usage']['free_memory'],
                'buffer' => $status['memory_usage']['buffer_size'],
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
    $precision = 2;
    $value = $bytes;
    $unitIndex = 0;
    while ($value >= 1024 && $unitIndex < count($units) - 1) {
        $value /= 1024;
        $unitIndex++;
    }
    return round($value, $precision) . ' ' . $units[$unitIndex];
};
?>
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <title>FerroSilicon</title>
    <style>
        :root {
            color-scheme: dark;
        }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
            background: radial-gradient(circle at top, #223 0%, #0b1324 55%, #050913 100%);
            color: #f8fafc;
            margin: 0;
        }
        main {
            max-width: 960px;
            margin: 72px auto;
            padding: 32px;
            background: rgba(15, 23, 42, 0.85);
            border-radius: 24px;
            box-shadow: 0 32px 80px rgba(15, 23, 42, 0.65);
        }
        h1 {
            font-size: 2.8rem;
            margin-bottom: 0.75rem;
        }
        section {
            margin-top: 32px;
        }
        h2 {
            font-size: 1.6rem;
            margin-bottom: 0.75rem;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            background: rgba(12, 20, 35, 0.6);
            border-radius: 12px;
            overflow: hidden;
        }
        th, td {
            padding: 14px 18px;
            border-bottom: 1px solid rgba(148, 163, 184, 0.2);
        }
        th {
            text-align: left;
            font-weight: 600;
            color: #e2e8f0;
        }
        td {
            color: #cbd5f5;
        }
        tr:last-child td {
            border-bottom: none;
        }
        .tag {
            display: inline-flex;
            align-items: center;
            gap: 6px;
            padding: 4px 12px;
            border-radius: 999px;
            background: rgba(59, 130, 246, 0.16);
            color: #bfdbfe;
            font-size: 0.85rem;
        }
        .tag.ok {
            background: rgba(16, 185, 129, 0.16);
            color: #bbf7d0;
        }
        .tag.err {
            background: rgba(248, 113, 113, 0.24);
            color: #fecaca;
        }
        code {
            background: rgba(30, 41, 59, 0.9);
            padding: 2px 6px;
            border-radius: 6px;
            font-family: ui-monospace, SFMono-Regular, SFMono, Menlo, Consolas, monospace;
        }
        .instructions {
            display: grid;
            gap: 12px;
            margin-top: 16px;
        }
        .instructions pre {
            background: rgba(15, 23, 42, 0.85);
            border-radius: 14px;
            padding: 16px;
            overflow-x: auto;
        }
        footer {
            margin-top: 40px;
            font-size: 0.9rem;
            color: rgba(226, 232, 240, 0.75);
        }
    </style>
</head>
<body>
<main>
    <header>
        <h1>FerroSilicon Stack Ready</h1>
        <p>Local Apple Silicon runtime orchestrated by launchd, Homebrew, and mkcert.</p>
        <p>Serving from <code><?= htmlspecialchars(getcwd(), ENT_QUOTES) ?></code></p>
    </header>

    <section>
        <h2>PHP Overview</h2>
        <table>
            <tr>
                <th>Version</th>
                <td><?= htmlspecialchars($phpVersion, ENT_QUOTES) ?></td>
            </tr>
            <tr>
                <th>SAPI</th>
                <td><?= htmlspecialchars($sapi, ENT_QUOTES) ?></td>
            </tr>
            <tr>
                <th>Loaded php.ini</th>
                <td><?= $loadedIni ? htmlspecialchars($loadedIni, ENT_QUOTES) : '<em>Not found</em>' ?></td>
            </tr>
            <tr>
                <th>Additional .ini files</th>
                <td><?= $additionalIni ? htmlspecialchars($additionalIni, ENT_QUOTES) : '<em>None detected</em>' ?></td>
            </tr>
        </table>
    </section>

    <section>
        <h2>OPcache</h2>
        <table>
            <tr>
                <th>Status</th>
                <td>
                    <span class="tag <?= $opcacheStatus['enabled'] ? 'ok' : 'err' ?>">
                        <?= $opcacheStatus['enabled'] ? 'Enabled' : 'Disabled' ?>
                    </span>
                </td>
            </tr>
            <tr>
                <th>JIT</th>
                <td><?= $opcacheStatus['jit'] ? 'Enabled' : 'Disabled' ?></td>
            </tr>
            <tr>
                <th>Memory</th>
                <td>
                    <?php if ($opcacheStatus['memory']): ?>
                        Used <?= $formatBytes($opcacheStatus['memory']['used']) ?>
                        • Free <?= $formatBytes($opcacheStatus['memory']['free']) ?>
                        • Buffer <?= $formatBytes($opcacheStatus['memory']['buffer']) ?>
                    <?php else: ?>
                        <em>Not available</em>
                    <?php endif; ?>
                </td>
            </tr>
        </table>
    </section>

    <section>
        <h2>PDO Connectivity (MariaDB)</h2>
        <table>
            <tr>
                <th>DSN</th>
                <td><code><?= htmlspecialchars($dsn, ENT_QUOTES) ?></code></td>
            </tr>
            <tr>
                <th>Status</th>
                <td>
                    <span class="tag <?= $pdoStatus['ok'] ? 'ok' : 'err' ?>">
                        <?= $pdoStatus['ok'] ? 'Connected' : 'Not Connected' ?>
                    </span>
                    <?= htmlspecialchars($pdoStatus['message'], ENT_QUOTES) ?>
                </td>
            </tr>
        </table>
        <div class="instructions">
            <p><strong>Create the development account if missing:</strong></p>
            <pre><code>CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;</code></pre>
            <p>For security, avoid using the default root account without a password and never expose MariaDB beyond <code>127.0.0.1</code>.</p>
        </div>
    </section>

    <section>
        <h2>Quick Diagnostics</h2>
        <table>
            <tr>
                <th>ferroctl</th>
                <td><code>./scripts/ferroctl status</code></td>
            </tr>
            <tr>
                <th>SwiftUI Dashboard</th>
                <td>Open <code>App/FerroSilicon.xcodeproj</code> and run the <strong>FerroSilicon</strong> scheme.</td>
            </tr>
            <tr>
                <th>Logs</th>
                <td>Tail logs under <code>${STACK_HOME}/var/log</code> or use the SwiftUI app’s Logs tab.</td>
            </tr>
        </table>
    </section>

    <footer>
        PHP <?= htmlspecialchars($phpVersion, ENT_QUOTES) ?> • FerroSilicon stack served over Nginx, PHP-FPM, and MariaDB with mkcert TLS.
    </footer>
</main>
</body>
</html>
