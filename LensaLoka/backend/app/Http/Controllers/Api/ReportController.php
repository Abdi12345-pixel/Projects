<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\PortfolioItem;
use App\Models\User;
use App\Models\UserReport;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class ReportController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'reported_user_id' => ['required', 'integer', 'exists:users,id'],
            'portfolio_item_id' => ['nullable', 'integer', 'exists:portfolio_items,id'],
            'category' => [
                'required',
                Rule::in(['inappropriate_content', 'false_information', 'other']),
            ],
            'description' => ['required', 'string', 'min:10', 'max:2000'],
        ]);

        $reportedUser = User::where('role', 'vendor')
            ->findOrFail($validated['reported_user_id']);
        abort_if($reportedUser->is($request->user()), 422, 'Anda tidak dapat melaporkan akun sendiri.');

        if (isset($validated['portfolio_item_id'])) {
            PortfolioItem::where('user_id', $reportedUser->id)
                ->findOrFail($validated['portfolio_item_id']);
        }

        $report = UserReport::create([
            ...$validated,
            'reporter_id' => $request->user()->id,
            'status' => 'open',
        ]);

        return response()->json([
            'message' => 'Pengaduan berhasil dikirim ke admin.',
            'data' => ['id' => $report->id, 'status' => $report->status],
        ], 201);
    }
}
