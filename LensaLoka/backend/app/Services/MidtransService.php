<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;
use RuntimeException;

class MidtransService
{
    public function createSnapTransaction(array $payload): array
    {
        $serverKey = config('services.midtrans.server_key');
        if (! is_string($serverKey) || $serverKey === '') {
            throw new RuntimeException('MIDTRANS_SERVER_KEY belum dikonfigurasi.');
        }

        $response = Http::asJson()
            ->withBasicAuth($serverKey, '')
            ->acceptJson()
            ->timeout(20)
            ->post(config('services.midtrans.snap_url'), $payload);

        if ($response->failed()) {
            report(new RuntimeException('Midtrans Snap error: '.$response->body()));
            throw new RuntimeException('Gateway pembayaran sedang tidak tersedia.');
        }

        return $response->json();
    }

    public function isValidSignature(string $orderId, string $statusCode, string $grossAmount, string $signature): bool
    {
        $serverKey = (string) config('services.midtrans.server_key');

        return hash_equals(
            hash('sha512', $orderId.$statusCode.$grossAmount.$serverKey),
            $signature,
        );
    }

    public function getTransactionStatus(string $orderId): array
    {
        $serverKey = config('services.midtrans.server_key');
        if (! is_string($serverKey) || $serverKey === '') {
            throw new RuntimeException('MIDTRANS_SERVER_KEY belum dikonfigurasi.');
        }

        $response = Http::withBasicAuth($serverKey, '')
            ->acceptJson()
            ->timeout(20)
            ->get(rtrim(config('services.midtrans.api_url'), '/').'/v2/'.urlencode($orderId).'/status');
        if ($response->failed()) {
            throw new RuntimeException('Status transaksi Midtrans belum dapat diambil.');
        }

        return $response->json();
    }
}
