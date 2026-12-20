<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Atur Ulang Kata Sandi - LensaLoka</title>
    <style>
        :root { color-scheme: light; --forest: #2d3c26; --cream: #f4ebd5; --paper: #fffcf4; --ink: #30362b; --muted: #776f5c; }
        * { box-sizing: border-box; }
        body { min-height: 100vh; display: grid; place-items: center; margin: 0; padding: 24px; background: var(--cream); color: var(--ink); font: 16px/1.5 system-ui, sans-serif; }
        main { width: min(100%, 460px); padding: 28px; border: 1px solid #e2d4b5; border-radius: 18px; background: var(--paper); }
        h1 { margin: 0; color: var(--forest); font: 700 28px Georgia, serif; text-align: center; }
        p { color: var(--muted); text-align: center; }
        label { display: block; margin: 16px 0 6px; font-weight: 650; }
        input { width: 100%; padding: 12px; border: 1px solid #d5c7a6; border-radius: 10px; background: #fff; font: inherit; }
        button { width: 100%; margin-top: 20px; padding: 13px 16px; border: 0; border-radius: 999px; background: var(--forest); color: #fff; font: inherit; font-weight: 700; cursor: pointer; }
        .error { margin-top: 6px; color: #a12c23; }
    </style>
</head>
<body>
    <main>
        <h1>Buat Kata Sandi Baru</h1>
        <p>Gunakan kata sandi baru yang minimal 8 karakter.</p>
        @if ($errors->any())
            <p class="error">{{ $errors->first() }}</p>
        @endif
        <form method="post" action="{{ route('password.update') }}">
            @csrf
            <input type="hidden" name="token" value="{{ $token }}">
            <label for="email">Email</label>
            <input id="email" type="email" name="email" value="{{ old('email', $email) }}" autocomplete="email" required>
            <label for="password">Kata sandi baru</label>
            <input id="password" type="password" name="password" autocomplete="new-password" minlength="8" required>
            <label for="password_confirmation">Ulangi kata sandi baru</label>
            <input id="password_confirmation" type="password" name="password_confirmation" autocomplete="new-password" minlength="8" required>
            <button type="submit">Simpan Kata Sandi</button>
        </form>
    </main>
</body>
</html>
