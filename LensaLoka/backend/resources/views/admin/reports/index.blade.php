@extends('layouts.admin')

@section('title', 'Pengaduan · LensaLoka')

@section('content')
    <h1>Pengaduan pengguna</h1>
    <p>Pantau laporan pengguna dan status penanganannya.</p>

    @forelse ($reports as $report)
        <article class="card">
            <div class="row">
                <div>
                    <span class="pill">{{ $report->status === 'resolved' ? 'Selesai' : 'Perlu ditinjau' }}</span>
                    <h2>
                        @switch($report->category)
                            @case('inappropriate_content') Konten tidak sesuai @break
                            @case('false_information') Informasi tidak akurat @break
                            @default Lainnya
                        @endswitch
                    </h2>
                    <p>{{ $report->description }}</p>
                </div>
                <div>
                    <strong>Pelapor</strong>
                    <p>{{ $report->reporter->name }} · {{ $report->reporter->email }}</p>
                    <strong>Akun yang dilaporkan</strong>
                    <p>{{ $report->reportedUser->brand_name ?: $report->reportedUser->name }} · {{ $report->reportedUser->email }}</p>
                    <small>Dikirim {{ $report->created_at->format('d M Y, H:i') }}</small>
                </div>
            </div>

            @if ($report->resolution_note)
                <p><strong>Catatan admin:</strong> {{ $report->resolution_note }}</p>
            @endif
        </article>
    @empty
        <section class="card"><h2>Belum ada pengaduan</h2><p>Laporan pengguna akan tercatat di sini.</p></section>
    @endforelse

    {{ $reports->links() }}
@endsection
