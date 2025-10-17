<?php
\header('Content-Type: text/html; charset=utf-8');
?>
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <title>FerroSilicon</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; background: #0f172a; color: #f8fafc; margin: 0; }
        main { max-width: 640px; margin: 120px auto; text-align: center; }
        h1 { font-size: 2.5rem; margin-bottom: 0.5rem; }
        p { margin: 0.5rem 0; color: #e2e8f0; }
        code { background: rgba(15, 23, 42, 0.8); padding: 0.25rem 0.5rem; border-radius: 6px; }
    </style>
</head>
<body>
<main>
    <h1>FerroSilicon Stack Ready</h1>
    <p>Your local Nginx + PHP + MariaDB environment is online.</p>
    <p>Document root: <code><?= htmlspecialchars(getcwd(), ENT_QUOTES) ?></code></p>
</main>
</body>
</html>
