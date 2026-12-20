@extends('layouts.admin')

@section('title', 'Monitoring & Pendapatan · LensaLoka')

@section('content')
    <h1>Monitoring platform</h1>
    <p>Seluruh pembayaran, verifikasi vendor, komisi, dan premium berjalan otomatis. Admin hanya memantau aktivitas.</p>

    <div class="row">
        <section class="card"><strong>Total pembayaran</strong><h2>{{ $summary['payment_count'] }}</h2><small>Rp {{ number_format($summary['paid_amount'], 0, ',', '.') }} sudah dibayar</small></section>
        <section class="card"><strong>Menunggu proses</strong><h2>{{ $summary['pending_count'] }}</h2><small>Status diproses otomatis oleh gateway</small></section>
        <section class="card"><strong>Total pemasukan</strong><h2>Rp {{ number_format($summary['revenue_total'], 0, ',', '.') }}</h2><small>Komisi + premium vendor</small></section>
        <section class="card"><strong>Komisi transaksi</strong><h2>Rp {{ number_format($summary['commission_total'], 0, ',', '.') }}</h2><small>{{ config('lensaloka.transaction_commission_percent') }}% dari booking selesai</small></section>
        <section class="card"><strong>Premium vendor</strong><h2>Rp {{ number_format($summary['premium_total'], 0, ',', '.') }}</h2><small>Langganan 30 hari</small></section>
    </div>

    <h2>Aktivitas pembayaran terbaru</h2>
    <section class="card">
        @forelse ($recentPayments as $payment)
            <div class="row" style="padding: 10px 0; border-bottom: 1px solid #e2d4b5">
                <div><strong>Booking #{{ $payment->booking_id }} · {{ $payment->stage === 'deposit' ? 'DP' : 'Pelunasan' }}</strong><p>{{ $payment->booking->client->name }} → {{ $payment->booking->vendor->brand_name ?: $payment->booking->vendor->name }}</p></div>
                <div><strong>Rp {{ number_format($payment->amount, 0, ',', '.') }}</strong><p>{{ $payment->transfer_method === 'midtrans' ? 'Midtrans' : 'Transfer manual' }} · {{ $payment->verification_status }}</p></div>
            </div>
        @empty
            <p>Belum ada aktivitas pembayaran.</p>
        @endforelse
    </section>

    <h2>Arus pemasukan</h2>
    <section class="card">
        @forelse ($recentRevenue as $revenue)
            <div class="row" style="padding: 10px 0; border-bottom: 1px solid #e2d4b5">
                <div><strong>{{ $revenue->type === 'premium_subscription' ? 'Premium Vendor' : 'Komisi Booking' }}</strong><p>{{ $revenue->reference }} · {{ $revenue->occurred_at->format('d M Y, H:i') }}</p></div>
                <strong>Rp {{ number_format($revenue->amount, 0, ',', '.') }}</strong>
            </div>
        @empty
            <p>Belum ada pemasukan tercatat.</p>
        @endforelse
    </section>
@endsection
