<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\PortfolioItem;
use App\Models\User;
use App\Models\UserReport;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\View\View;

class AdminManagementController extends Controller
{
    public function users(): View
    {
        $users = User::query()
            ->whereIn('role', ['client', 'vendor'])
            ->with(['portfolioItems' => fn ($query) => $query->latest()->limit(6)])
            ->latest()
            ->paginate(25);

        return view('admin.users.index', compact('users'));
    }

    public function deletePortfolioItem(PortfolioItem $portfolioItem): RedirectResponse
    {
        $path = $portfolioItem->image_path;
        if (! str_starts_with($path, 'http://') && ! str_starts_with($path, 'https://')) {
            Storage::disk('public')->delete($path);
        }
        $portfolioItem->delete();

        return back()->with('status', 'Konten portofolio telah dihapus.');
    }

    public function reports(): View
    {
        $reports = UserReport::with([
            'reporter:id,name,email',
            'reportedUser:id,name,email,brand_name',
            'portfolioItem',
        ])->latest()->paginate(30);

        return view('admin.reports.index', compact('reports'));
    }

    public function resolveReport(Request $request, UserReport $userReport): RedirectResponse
    {
        $validated = $request->validate([
            'resolution_note' => ['nullable', 'string', 'max:1000'],
        ]);
        abort_if($userReport->status === 'resolved', 409, 'Pengaduan ini sudah diselesaikan.');

        $userReport->update([
            'status' => 'resolved',
            'resolution_note' => $validated['resolution_note'] ?? null,
        ]);

        return back()->with('status', 'Pengaduan ditandai selesai.');
    }
}
