<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\MediaController;
use App\Http\Controllers\Api\BookingController;
use App\Http\Controllers\Api\CalendarController;
use App\Http\Controllers\Api\ChatController;
use App\Http\Controllers\Api\NotificationController;
use App\Http\Controllers\Api\PaymentController;
use App\Http\Controllers\Api\ReportController;
use App\Http\Controllers\Api\ReviewController;
use App\Http\Controllers\Api\VendorCatalogController;
use App\Http\Controllers\Api\VendorController;
use Illuminate\Support\Facades\Route;

Route::post('/auth/register', [AuthController::class, 'register']);
Route::post('/auth/login', [AuthController::class, 'login']);
Route::post('/auth/forgot-password', [AuthController::class, 'sendPasswordResetLink'])
    ->middleware('throttle:6,1');
Route::get('/media/{disk}/{path}', [MediaController::class, 'show'])
    ->where('path', '.*');
Route::get('/vendors', [VendorController::class, 'index']);
Route::get('/vendors/{vendor}', [VendorController::class, 'show']);
Route::get('/vendors/{vendor}/calendar', [CalendarController::class, 'index']);
Route::get('/vendors/{vendor}/reviews', [ReviewController::class, 'index']);
Route::post('/payments/midtrans/notification', [PaymentController::class, 'midtransNotification']);

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/me', [AuthController::class, 'me']);
    Route::put('/profile', [AuthController::class, 'updateProfile']);
    Route::post('/profile/photo', [AuthController::class, 'uploadProfilePhoto']);
    Route::post('/auth/logout', [AuthController::class, 'logout']);
    Route::get('/chat', [ChatController::class, 'index']);
    Route::get('/chat/vendors/{vendor}', [ChatController::class, 'show']);
    Route::post('/chat/vendors/{vendor}/messages', [ChatController::class, 'store']);
    Route::get('/chat/conversations/{conversation}', [ChatController::class, 'showConversation']);
    Route::post('/chat/conversations/{conversation}/messages', [ChatController::class, 'storeConversation']);
    Route::get('/notifications', [NotificationController::class, 'index']);
    Route::post('/reports', [ReportController::class, 'store']);
    Route::post('/notifications/read-all', [NotificationController::class, 'markAllRead']);
    Route::post('/notifications/{notification}/read', [NotificationController::class, 'markRead']);
    Route::get('/bookings', [BookingController::class, 'index']);
    Route::get('/bookings/{booking}', [BookingController::class, 'show']);
    Route::post('/bookings/{booking}/payments', [PaymentController::class, 'store']);
    Route::post('/bookings/{booking}/payments/midtrans', [PaymentController::class, 'createGatewayPayment']);
    Route::post('/bookings/{booking}/payments/midtrans/sync', [PaymentController::class, 'syncGatewayPayment']);
    Route::post('/vendor/premium-payment', [PaymentController::class, 'createPremiumPayment'])
        ->middleware('role:vendor');
    Route::post('/vendor/premium-payment/sync', [PaymentController::class, 'syncPremiumPayment'])
        ->middleware('role:vendor');
    Route::post('/bookings/{booking}/confirm-event', [BookingController::class, 'confirmEvent'])
        ->middleware('role:vendor');
    Route::post('/bookings/{booking}/accept', [BookingController::class, 'accept'])
        ->middleware('role:vendor');
    Route::post('/bookings/{booking}/reject', [BookingController::class, 'reject'])
        ->middleware('role:vendor');
    Route::post('/bookings/{booking}/cancel', [BookingController::class, 'cancel'])
        ->middleware('role:client');
    Route::put('/bookings/{booking}/event-details', [BookingController::class, 'updateEventDetails'])
        ->middleware('role:client');
    Route::post('/bookings/{booking}/preview', [BookingController::class, 'submitPreview'])
        ->middleware('role:vendor');
    Route::post('/bookings/{booking}/approve-preview', [BookingController::class, 'approvePreview'])
        ->middleware('role:client');
    Route::post('/bookings/{booking}/request-revision', [BookingController::class, 'requestRevision'])
        ->middleware('role:client');
    Route::post('/bookings/{booking}/review', [ReviewController::class, 'store'])
        ->middleware('role:client');
    Route::post('/vendors/{vendor}/bookings', [BookingController::class, 'store'])
        ->middleware('role:client');

    Route::middleware('role:vendor')->group(function () {
        Route::put('/vendor/profile', [VendorController::class, 'updateProfile']);
        Route::post('/vendor/packages', [VendorCatalogController::class, 'createPackage']);
        Route::put('/vendor/packages/{package}', [VendorCatalogController::class, 'updatePackage']);
        Route::delete('/vendor/packages/{package}', [VendorCatalogController::class, 'deletePackage']);
        Route::post('/vendor/portfolio', [VendorCatalogController::class, 'createPortfolioItem']);
        Route::delete('/vendor/portfolio/{portfolioItem}', [VendorCatalogController::class, 'deletePortfolioItem']);
        Route::post('/vendor/calendar/blocks', [CalendarController::class, 'block']);
        Route::delete('/vendor/calendar/blocks/{date}', [CalendarController::class, 'unblock']);
    });
});
