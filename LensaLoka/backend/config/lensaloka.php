<?php

$depositPercent = (int) env('LENSALOKA_DEPOSIT_PERCENT', 30);

if ($depositPercent < 1 || $depositPercent > 99) {
    throw new InvalidArgumentException('LENSALOKA_DEPOSIT_PERCENT must be between 1 and 99.');
}

return [
    'categories' => ['Wedding', 'Wisuda', 'Event', 'Produk'],
    'deposit_percent' => $depositPercent,
    'transaction_commission_percent' => (int) env('LENSALOKA_COMMISSION_PERCENT', 5),
    'premium_monthly_amount' => (int) env('LENSALOKA_PREMIUM_MONTHLY_AMOUNT', 99000),
];
