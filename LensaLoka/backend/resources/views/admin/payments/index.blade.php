@extends('layouts.admin')

@section('title', 'Verifikasi Pembayaran · LensaLoka')

@section('content')
    <h1>Verifikasi pembayaran</h1>
    <p>Periksa bukti transfer lalu setujui atau minta klien mengirim bukti baru. Semua status dana di sini adalah simulasi.</p>

    <div class="row">
        <section class="card">
            <strong>Menunggu verifikasi</strong>
            <h2>{{ $summary['pending_count'] }} bukti · Rp {{ number_format($summary['pending_amount'], 0, ',', '.') }}</h2>
        </section>
        <section class="card">
            <strong>Terverifikasi (simulasi)</strong>
            <h2>{{ $summary['verified_count'] }} bukti · Rp {{ number_format($summary['verified_amount'], 0, ',', '.') }}</h2>
        </section>
        <section class="card">
            <strong>Ditolak</strong>
            <h2>{{ $summary['rejected_count'] }} bukti</h2>
        </section>
    </div>

    <h2>Bukti menunggu verifikasi</h2>
    @forelse ($payments as $payment)
        @php($booking = $payment->booking)
        <article class="card">
            <div class="row">
                <div>
                    <span class="pill">{{ $payment->stage === 'deposit' ? 'DP' : 'Pelunasan' }}</span>
                    <h2>Booking #{{ $booking->id }} · Rp {{ number_format($payment->amount, 0, ',', '.') }}</h2>
                    <p>Metode: {{ $payment->transfer_method === 'ewallet' ? 'E-wallet' : 'Transfer bank' }}</p>
                </div>
                <div>
                    <strong>{{ $booking->client->name }}</strong>
                    <p>Klien · {{ $booking->client->email }}</p>
                    <strong>{{ $booking->vendor->brand_name }}</strong>
                    <p>{{ $booking->package->name }} · {{ $booking->date?->format('d M Y') }}</p>
                </div>
                <div>
                    <a class="button" href="{{ route('admin.payments.proof', $payment) }}" target="_blank" rel="noopener">Buka bukti</a>
                    <p><small>Dikirim {{ $payment->created_at->format('d M Y, H:i') }}</small></p>
                </div>
            </div>
            <div class="actions">
                <form method="post" action="{{ route('admin.payments.approve', $payment) }}">
                    @csrf
                    <button type="submit">Setujui bukti</button>
                </form>
                <form method="post" action="{{ route('admin.payments.reject', $payment) }}" style="flex: 1; min-width: 260px">
                    @csrf
                    <label for="reason-{{ $payment->id }}">Alasan jika bukti ditolak</label>
                    <textarea id="reason-{{ $payment->id }}" name="reason" required maxlength="1000" placeholder="Contoh: nominal atau informasi transfer tidak terbaca"></textarea>
                    <div class="actions"><button class="secondary" type="submit">Minta bukti baru</button></div>
                </form>
            </div>
        </article>
    @empty
        <section class="card">
            <h2>Semua beres!</h2>
            <p>Belum ada bukti pembayaran yang menunggu verifikasi.</p>
        </section>
    @endforelse

    <h2>Riwayat transaksi terbaru</h2>
    <section class="card">
        @forelse ($recentPayments as $payment)
            <div class="row" style="padding: 10px 0; border-bottom: 1px solid #e2d4b5">
                <div>
                    <strong>Booking #{{ $payment->booking_id }} · {{ $payment->stage === 'deposit' ? 'DP' : 'Pelunasan' }}</strong>
                    <p>{{ $payment->booking->client->name }} → {{ $payment->booking->vendor->brand_name }}</p>
                </div>
                <div>
                    <strong>Rp {{ number_format($payment->amount, 0, ',', '.') }}</strong>
                    <p>{{ match ($payment->verification_status) { 'pending' => 'Menunggu verifikasi', 'verified_simulated' => 'Terverifikasi (simulasi)', 'rejected' => 'Ditolak', default => $payment->verification_status } }}</p>
                </div>
            </div>
        @empty
            <p>Belum ada transaksi.</p>
        @endforelse
    </section>
@endsection
