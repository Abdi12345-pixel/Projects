<?php

$depositPercent = (int) env('LENSALOKA_DEPOSIT_PERCENT', 30);

if ($depositPercent < 1 || $depositPercent > 99) {
    throw new InvalidArgumentException('LENSALOKA_DEPOSIT_PERCENT must be between 1 and 99.');
}

return [
    'categories' => ['Wedding', 'Wisuda', 'Event', 'Produk'],
    'deposit_percent' => $depositPercent,
];
