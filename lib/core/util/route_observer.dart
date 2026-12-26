import 'package:flutter/material.dart';
import 'package:my_app/core/app_routes.dart';
import 'package:my_app/core/util/logger.dart';

/// Tracks the currently active Flutter route/screen for automatic API logging
/// while preserving compatibility with [RouteAware] subscribers like [Homescreen].
class TelemetryRouteObserver extends RouteObserver<ModalRoute<void>> {
  static const Map<String, String> _routeScreenNames = {
    '/': 'MainScreen',
    AppRoutes.home: 'MainScreen',
    AppRoutes.onboarding: 'OnboardingScreen',
    AppRoutes.logIn: 'LogInScreen',
    AppRoutes.signUp: 'SignUpScreen',
    AppRoutes.googlePasswordSetup: 'GooglePasswordSetupScreen',
    AppRoutes.search: 'SearchScreen',
    AppRoutes.message: 'MessageScreen',
    AppRoutes.settingsMain: 'SettingsMainScreen',
    AppRoutes.profileEdit: 'ProfileEditScreen',
    AppRoutes.accountsMain: 'AccountsScreen',
    AppRoutes.blockedUsers: 'BlockedUsersScreen',
    AppRoutes.changePassword: 'ChangePasswordScreen',
    AppRoutes.verifyEmail: 'VerifyEmailScreen',
    AppRoutes.profileSetup: 'ProfileSetupScreen',
    AppRoutes.userProfile: 'UserProfileScreen',
    AppRoutes.createGroupChat: 'CreateGroupChatScreen',
    AppRoutes.newChat: 'NewChatScreen',
    AppRoutes.notifications: 'NotificationsScreen',
    AppRoutes.chatSettings: 'ChatSettingsScreen',
    AppRoutes.archivedChats: 'ArchivedChatsScreen',
    AppRoutes.sharedMedia: 'SharedMediaScreen',
  };

  static String resolveScreenName(Route<dynamic>? route) {
    if (route == null) return 'UnknownScreen';
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) {
      return _routeScreenNames[name] ?? name;
    }
    if (route is PageRoute) {
      return route.runtimeType.toString();
    }
    return 'ModalRoute';
  }

  void _updateCurrentRoute(Route<dynamic>? route) {
    if (route is PageRoute) {
      ApiLogContext.instance.setScreen(resolveScreenName(route));
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _updateCurrentRoute(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _updateCurrentRoute(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _updateCurrentRoute(previousRoute);
  }
}

final TelemetryRouteObserver routeObserver = TelemetryRouteObserver();
