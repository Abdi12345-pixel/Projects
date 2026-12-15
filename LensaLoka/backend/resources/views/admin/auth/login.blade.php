@extends('layouts.admin')

@section('title', 'Masuk Admin · LensaLoka')

@section('content')
    <section class="card" style="max-width: 480px; margin: 8vh auto">
        <h1>Masuk sebagai admin</h1>
        <p>Verifikasi bukti pembayaran yang dikirim klien.</p>
        <form method="post" action="{{ route('admin.login.store') }}">
            @csrf
            <label for="email">Email</label>
            <input id="email" name="email" type="email" value="{{ old('email') }}" required autofocus autocomplete="username">
            @error('email') <div class="error">{{ $message }}</div> @enderror
            <label for="password">Kata sandi</label>
            <input id="password" name="password" type="password" required autocomplete="current-password">
            @error('password') <div class="error">{{ $message }}</div> @enderror
            <div class="actions">
                <button type="submit">Masuk</button>
            </div>
        </form>
        <p><small>Panel ini hanya untuk demo verifikasi simulasi, bukan koneksi bank.</small></p>
    </section>
@endsection
