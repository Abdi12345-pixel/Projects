<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>@yield('title', 'Admin LensaLoka')</title>
    <style>
        :root { color-scheme: light; --forest: #2d3c26; --gold: #c2a05b; --cream: #f4ebd5; --paper: #fffcf4; --ink: #30362b; --muted: #776f5c; }
        * { box-sizing: border-box; }
        body { margin: 0; background: var(--cream); color: var(--ink); font: 15px/1.5 system-ui, sans-serif; }
        header { display: flex; justify-content: space-between; align-items: center; gap: 16px; padding: 18px max(20px, calc((100% - 1120px) / 2)); background: var(--forest); color: #f2d58a; }
        header strong { font-family: Georgia, serif; font-size: 21px; }
        header nav { display: flex; flex-wrap: wrap; gap: 14px; align-items: center; }
        header nav a { color: #fff; text-decoration: none; font-weight: 650; }
        header form { margin: 0; }
        main { width: min(1120px, calc(100% - 32px)); margin: 32px auto; }
        h1, h2 { font-family: Georgia, serif; color: var(--forest); }
        h1 { margin: 0 0 8px; }
        p { color: var(--muted); }
        .card { margin: 18px 0; padding: 20px; border: 1px solid #e2d4b5; border-radius: 16px; background: var(--paper); }
        .row { display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 12px; }
        .pill { display: inline-block; padding: 4px 10px; border-radius: 999px; background: #e9e2d2; color: var(--forest); font-size: 12px; font-weight: 700; }
        label { display: block; margin: 10px 0 5px; font-weight: 650; }
        input, textarea { width: 100%; padding: 11px 12px; border: 1px solid #d5c7a6; border-radius: 10px; background: #fff; font: inherit; }
        textarea { min-height: 76px; resize: vertical; }
        button, .button { display: inline-block; padding: 10px 15px; border: 0; border-radius: 10px; background: var(--forest); color: #fff; font: inherit; font-weight: 700; text-decoration: none; cursor: pointer; }
        button.secondary { background: #f0dfc0; color: var(--forest); }
        .actions { display: flex; flex-wrap: wrap; gap: 10px; align-items: end; margin-top: 16px; }
        .alert { padding: 12px 14px; border-radius: 10px; background: #e5efd9; color: var(--forest); }
        .error { margin: 5px 0; color: #a12c23; }
        .proof { max-width: 220px; max-height: 180px; border: 1px solid #e2d4b5; border-radius: 8px; object-fit: contain; }
        small { color: var(--muted); }
    </style>
</head>
<body>
    <header>
        <strong>LensaLoka <span style="font: 13px system-ui; color: #fff">Admin</span></strong>
        @auth
            <nav aria-label="Navigasi admin">
                <a href="{{ route('admin.payments.index') }}">Monitoring</a>
                <a href="{{ route('admin.users.index') }}">Pengguna</a>
                <a href="{{ route('admin.reports.index') }}">Pengaduan</a>
            </nav>
            <form method="post" action="{{ route('admin.logout') }}">
                @csrf
                <button class="secondary" type="submit">Keluar</button>
            </form>
        @endauth
    </header>
    <main>
        @if (session('status'))
            <div class="alert">{{ session('status') }}</div>
        @endif
        @if ($errors->any())
            <div class="alert error">{{ $errors->first() }}</div>
        @endif
        @yield('content')
    </main>
</body>
</html>
