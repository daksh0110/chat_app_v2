import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_app/core/app_routes.dart';
import 'package:my_app/core/network/api_client.dart';
import 'package:my_app/core/util/logger.dart';
import 'package:my_app/data/services/user_api_service.dart';
import 'package:my_app/data/services/notification_service.dart';
import 'package:my_app/modal/upload_responses/upload_attachment.dart';
import 'package:my_app/modal/user.modal.dart';
import 'package:my_app/providers/database_provider.dart';

import 'package:my_app/providers/socket_provider.dart';
import 'package:my_app/providers/tables/user_preference_table_provider.dart';
import 'package:my_app/providers/tables/users_table_provider.dart';
import 'package:my_app/providers/token_provider.dart';

enum AuthState { authenticated, unauthenticated }

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  @override
  Future<AuthState> build() async {
    final token = await ref.watch(tokenProvider.future);

    if (token != null && token.isNotEmpty) {
      unawaited(_validateSavedToken(token));
      return AuthState.authenticated;
    }

    return AuthState.unauthenticated;
  }

  Future<void> _validateSavedToken(String token) async {
    try {
      final authResponse = await UserApiService(
        ApiClient(),
      ).authenticate(token: token);

      if (!authResponse.success &&
          await ref.read(tokenProvider.future) == token) {
        await logout();
      } else if (authResponse.success) {
        try {
          final profile = await UserApiService(
            ApiClient(),
          ).getMyProfile(token: token);

          if (profile.data != null) {
            ApiLogContext.instance.setUserId(profile.data!.id);
            final userTableProvider = ref.read(usersTableProvider.notifier);
            await userTableProvider.updateUserProfile(
              UserModel(
                id: profile.data!.id,
                name: profile.data!.name,
                email: profile.data!.email,
                bio: profile.data?.bio ?? "",
              ),
              profile.data!.media != null
                  ? UploadAttachment(
                      key: profile.data!.media!.key,
                      contentType: profile.data!.media!.contentType,
                      type: profile.data!.media!.type,
                      actorId: profile.data!.id,
                      name: profile.data!.media!.name,
                      url: profile.data!.media!.url,
                    )
                  : null,
            );
          }
        } catch (e) {
          debugPrint('Unable to sync profile on session restore: $e');
        }
      }
    } catch (error) {
      debugPrint('Unable to validate saved session while offline: $error');
    }
  }

  Future<void> login(String token) async {
    await ref.read(tokenProvider.notifier).setToken(token);

    final profile = await UserApiService(
      ApiClient(),
    ).getMyProfile(token: token);

    if (profile.data == null) {
      throw Exception("Failed to fetch user profile.");
    }

    final userTableProvider = ref.read(usersTableProvider.notifier);
    await userTableProvider.updateUserProfile(
      UserModel(
        id: profile.data!.id,
        name: profile.data!.name,
        email: profile.data!.email,
        bio: profile.data?.bio ?? "",
      ),
      profile.data!.media != null
          ? UploadAttachment(
              key: profile.data!.media!.key,
              contentType: profile.data!.media!.contentType,
              type: profile.data!.media!.type,
              actorId: profile.data!.id,
              name: profile.data!.media!.name,
              url: profile.data!.media!.url,
            )
          : null,
    );

    await ref
        .read(userPreferenceTableProvider.notifier)
        .setCurrentUser(profile.data!.id, token);
    ApiLogContext.instance.setUserId(profile.data!.id);

    ref.read(socketProvider).connect(token);

    state = const AsyncData(AuthState.authenticated);
  }

  Future<void> logout() async {
    final db = ref.read(databaseProvider);

    await db.clearAllData();
    await ref.read(tokenProvider.notifier).clear();
    ApiLogContext.instance.clearUserId();
    ref.read(socketProvider).disconnect();

    state = const AsyncData(AuthState.unauthenticated);
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      AppRoutes.onboarding,
      (route) => false,
    );
  }
}
