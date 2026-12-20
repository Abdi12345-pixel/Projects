<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;

class AuthController extends Controller
{
    public function register(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:8'],
            'role' => ['required', Rule::in(['client', 'vendor'])],
        ]);

        $user = User::create($validated);

        return response()->json([
            'user' => $this->userData($user),
            'token' => $user->createToken('mobile')->plainTextToken,
        ], 201);
    }

    public function login(Request $request): JsonResponse
    {
        $credentials = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
        ]);

        $user = User::where('email', $credentials['email'])->first();

        if (! $user || ! Hash::check($credentials['password'], $user->password)) {
            return response()->json(['message' => 'Email atau kata sandi tidak sesuai.'], 401);
        }
        if ($user->role === 'admin') {
            return response()->json(['message' => 'Akun admin masuk melalui panel web.'], 403);
        }

        return response()->json([
            'user' => $this->userData($user),
            'token' => $user->createToken('mobile')->plainTextToken,
        ]);
    }

    public function sendPasswordResetLink(Request $request): JsonResponse
    {
        $request->validate([
            'email' => ['required', 'email', 'max:255'],
        ]);

        Password::sendResetLink($request->only('email'));

        return response()->json([
            'message' => 'Jika email terdaftar, tautan untuk membuat kata sandi baru akan dikirim.',
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return response()->json(['message' => 'Anda berhasil keluar.']);
    }

    public function me(Request $request): JsonResponse
    {
        return response()->json(['user' => $this->userData($request->user())]);
    }

    public function updateProfile(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
        ]);

        $request->user()->update($validated);

        return response()->json(['user' => $this->userData($request->user()->fresh())]);
    }

    public function uploadProfilePhoto(Request $request): JsonResponse
    {
        $request->validate([
            'photo' => ['required', 'image', 'max:5120'],
        ]);

        $user = $request->user();
        if ($user->profile_photo_path) {
            Storage::disk('public')->delete($user->profile_photo_path);
        }
        $user->update([
            'profile_photo_path' => $request->file('photo')->store('profile-photos', 'public'),
        ]);

        return response()->json(['user' => $this->userData($user->fresh())]);
    }

    private function userData(User $user): array
    {
        $data = $user->only([
            'id',
            'name',
            'email',
            'role',
            'vendor_verified_at',
            'brand_name',
            'city',
            'specialization',
            'whatsapp',
            'premium_plan',
            'premium_until',
        ]);
        $data['profile_photo_url'] = $user->profile_photo_path
            ? request()->getSchemeAndHttpHost().'/storage/'.$user->profile_photo_path
            : null;

        return $data;
    }
}
