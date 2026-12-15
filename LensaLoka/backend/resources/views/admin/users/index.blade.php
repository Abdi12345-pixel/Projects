@extends('layouts.admin')

@section('title', 'Pengguna · LensaLoka')

@section('content')
    <h1>Data pengguna</h1>
    <p>Periksa data klien dan vendor. Vendor yang disetujui akan tampil di pencarian dan dapat menerima booking.</p>

    @forelse ($users as $user)
        <article class="card">
            <div class="row">
                <div>
                    <span class="pill">{{ $user->role === 'vendor' ? 'Vendor' : 'Klien' }}</span>
                    <h2>{{ $user->role === 'vendor' ? ($user->brand_name ?: $user->name) : $user->name }}</h2>
                    <p>{{ $user->name }} · {{ $user->email }}</p>
                </div>
                @if ($user->role === 'vendor')
                    <div>
                        <p>{{ $user->city ?: 'Kota belum diisi' }} · {{ $user->specialization ?: 'Spesialisasi belum diisi' }}</p>
                        @if ($user->vendor_verified_at)
                            <span class="pill">Terverifikasi</span>
                        @else
                            <span class="pill">Menunggu verifikasi</span>
                            @if (filled($user->brand_name) && filled($user->city) && filled($user->specialization) && filled($user->whatsapp))
                                <form method="post" action="{{ route('admin.vendors.verify', $user) }}" class="actions">
                                    @csrf
                                    <button type="submit">Verifikasi vendor</button>
                                </form>
                            @else
                                <p><small>Lengkapi profil sebelum verifikasi.</small></p>
                            @endif
                        @endif
                    </div>
                @else
                    <div><small>Terdaftar {{ $user->created_at->format('d M Y') }}</small></div>
                @endif
            </div>

            @if ($user->role === 'vendor')
                <h3>Konten portofolio</h3>
                @forelse ($user->portfolioItems as $item)
                    <div class="row" style="align-items: center; margin: 12px 0">
                        <div>
                            <img
                                class="proof"
                                src="{{ str_starts_with($item->image_path, 'http') ? $item->image_path : asset('storage/'.$item->image_path) }}"
                                alt="{{ $item->caption ?: 'Karya portofolio' }}"
                            >
                            <p>{{ $item->caption ?: 'Tanpa caption' }} · {{ $item->category }}</p>
                        </div>
                        <form method="post" action="{{ route('admin.portfolio.delete', $item) }}" onsubmit="return confirm('Hapus konten portofolio ini?')">
                            @csrf
                            @method('DELETE')
                            <button class="secondary" type="submit">Hapus konten</button>
                        </form>
                    </div>
                @empty
                    <p>Belum ada konten portofolio.</p>
                @endforelse
            @endif
        </article>
    @empty
        <section class="card"><p>Belum ada akun klien atau vendor.</p></section>
    @endforelse

    {{ $users->links() }}
@endsection
