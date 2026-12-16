<?php
declare(strict_types=1);

require __DIR__ . '/../vendor/autoload.php';

use App\Greeter;

$name = trim($_GET['name'] ?? '');
$greeter = new Greeter();
?>
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>demo</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 560px; margin: 40px auto; padding: 0 16px; }
    input, button { font-size: 16px; padding: 8px 12px; }
  </style>
</head>
<body>
  <h1><?= htmlspecialchars($greeter->greet($name ?: 'monde')) ?></h1>
  <form>
    <input name="name" placeholder="Votre nom" value="<?= htmlspecialchars($name) ?>">
    <button>Saluer</button>
  </form>
  <p>PHP <?= PHP_VERSION ?></p>
</body>
</html>
