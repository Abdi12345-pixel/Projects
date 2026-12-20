<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ChatMessage;
use App\Models\Conversation;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ChatController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $query = Conversation::with(['client:id,name,email,role,brand_name', 'vendor:id,name,email,role,brand_name'])
            ->withCount(['messages as unread_count' => fn ($query) => $query
                ->where('sender_id', '!=', $user->id)
                ->whereNull('read_at')]);
        $query->where($user->role === 'vendor' ? 'vendor_id' : 'client_id', $user->id);

        return response()->json([
            'data' => $query->latest('updated_at')->get()->map(fn (Conversation $conversation) => [
                'id' => $conversation->id,
                'client' => $this->userData($conversation->client),
                'vendor' => $this->userData($conversation->vendor),
                'unread_count' => $conversation->unread_count,
                'updated_at' => $conversation->updated_at?->toIso8601String(),
            ]),
        ]);
    }

    public function show(Request $request, User $vendor): JsonResponse
    {
        abort_unless($vendor->role === 'vendor', 404);
        $user = $request->user();
        $conversation = Conversation::firstOrCreate([
            'client_id' => $user->role === 'client' ? $user->id : $vendor->id,
            'vendor_id' => $user->role === 'vendor' ? $user->id : $vendor->id,
        ]);
        abort_unless($conversation->client_id === $user->id || $conversation->vendor_id === $user->id, 403);

        $messages = $conversation->messages()->with('sender:id,name,role')->oldest()->get();
        $conversation->messages()->where('sender_id', '!=', $user->id)->whereNull('read_at')->update(['read_at' => now()]);

        return response()->json([
            'conversation' => ['id' => $conversation->id, 'vendor' => $this->userData($conversation->vendor()->firstOrFail())],
            'data' => $messages->map(fn (ChatMessage $message) => $this->messageData($message)),
        ]);
    }

    public function store(Request $request, User $vendor): JsonResponse
    {
        abort_unless($vendor->role === 'vendor', 404);
        $validated = $request->validate(['body' => ['required', 'string', 'max:2000']]);
        $user = $request->user();
        $clientId = $user->role === 'client' ? $user->id : $vendor->id;
        $vendorId = $user->role === 'vendor' ? $user->id : $vendor->id;
        $conversation = Conversation::firstOrCreate(['client_id' => $clientId, 'vendor_id' => $vendorId]);
        $message = $conversation->messages()->create(['sender_id' => $user->id, 'body' => trim($validated['body'])]);
        return response()->json(['data' => $this->messageData($message->load('sender:id,name,role'))], 201);
    }

    public function showConversation(Request $request, Conversation $conversation): JsonResponse
    {
        $this->authorizeConversation($request, $conversation);
        $user = $request->user();
        $messages = $conversation->messages()->with('sender:id,name,role')->oldest()->get();
        $conversation->messages()->where('sender_id', '!=', $user->id)->whereNull('read_at')->update(['read_at' => now()]);

        return response()->json([
            'conversation' => [
                'id' => $conversation->id,
                'client' => $this->userData($conversation->client()->firstOrFail()),
                'vendor' => $this->userData($conversation->vendor()->firstOrFail()),
            ],
            'data' => $messages->map(fn (ChatMessage $message) => $this->messageData($message)),
        ]);
    }

    public function storeConversation(Request $request, Conversation $conversation): JsonResponse
    {
        $this->authorizeConversation($request, $conversation);
        $validated = $request->validate(['body' => ['required', 'string', 'max:2000']]);
        $message = $conversation->messages()->create([
            'sender_id' => $request->user()->id,
            'body' => trim($validated['body']),
        ]);
        $conversation->touch();

        return response()->json([
            'data' => $this->messageData($message->load('sender:id,name,role')),
        ], 201);
    }

    private function authorizeConversation(Request $request, Conversation $conversation): void
    {
        abort_unless(
            $conversation->client_id === $request->user()->id
                || $conversation->vendor_id === $request->user()->id,
            403,
        );
    }

    private function messageData(ChatMessage $message): array
    {
        return ['id' => $message->id, 'body' => $message->body, 'sender_id' => $message->sender_id, 'sender' => $this->userData($message->sender), 'read_at' => $message->read_at?->toIso8601String(), 'created_at' => $message->created_at?->toIso8601String()];
    }

    private function userData(User $user): array
    {
        return $user->only(['id', 'name', 'email', 'role', 'brand_name']);
    }
}
