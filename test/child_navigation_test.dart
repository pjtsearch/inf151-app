// Use FlutterFire's platform test APIs without runtime dependencies.
// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:cloud_firestore_platform_interface/src/pigeon/messages.pigeon.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inf151_app/app.dart';
import 'package:inf151_app/models/child.dart';
import 'package:inf151_app/screens/child_settings_page.dart';
import 'package:inf151_app/screens/manage_children_page.dart';
import 'package:inf151_app/services/goal_reminder_service.dart';
import 'package:inf151_app/widgets/child_id_qr_code.dart';

class _Auth extends FirebaseAuthPlatform {
  UserPlatform? user;
  int signOuts = 0;
  late final StreamController<UserPlatform?> changes =
      StreamController<UserPlatform?>.broadcast(
        onListen: () => changes.add(user),
      );

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({
    InternalUserDetails? currentUser,
    String? languageCode,
  }) => this;

  @override
  UserPlatform? get currentUser => user;

  @override
  Stream<UserPlatform?> authStateChanges() => changes.stream;

  @override
  Future<UserCredentialPlatform> signInAnonymously() async {
    user = _User(this);
    changes.add(user);
    return _Credential(auth: this, user: user);
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    user = null;
    changes.add(null);
  }
}

class _Credential extends UserCredentialPlatform {
  _Credential({required super.auth, super.user});
}

class _MultiFactor extends MultiFactorPlatform {
  _MultiFactor(super.auth);
}

class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
    : super(
        auth,
        _MultiFactor(auth),
        InternalUserDetails(
          userInfo: InternalUserInfo(
            uid: 'child-session',
            isAnonymous: true,
            isEmailVerified: false,
          ),
          providerData: [],
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final auth = _Auth();

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = auth;
  });

  setUp(() {
    auth.user = null;
    auth.signOuts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockDecodedMessageHandler<Object?>(
          BasicMessageChannel<Object?>(
            'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.documentReferenceGet',
            PigeonCodec(),
          ),
          (message) async => [
            InternalDocumentSnapshot(
              path: 'parents/child-session',
              data: null,
              metadata: InternalSnapshotMetadata(
                hasPendingWrites: false,
                isFromCache: false,
              ),
            ),
          ],
        );
  });

  tearDownAll(() => auth.changes.close());

  testWidgets('parent sign-in has a back button and bottom account action', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 520);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const GoalApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('I’m a parent'));
    await tester.pumpAndSettle();

    final header = find.byType(SliverAppBar);
    expect(
      (tester.widget<SliverAppBar>(header).title as Text).data,
      'Parent sign in',
    );
    final appBar = find.byType(AppBar);
    final expandedHeight = tester.getSize(appBar).height;
    expect(expandedHeight, greaterThan(kToolbarHeight));
    expect(find.text('Parent account'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);

    final createAccount = find.widgetWithText(
      FilledButton,
      'Create a parent account',
    );
    final bottom = tester.getRect(find.byType(Scaffold)).bottom;
    expect(
      tester.getRect(createAccount).bottom,
      inInclusiveRange(bottom - 24, bottom),
    );

    await tester.tap(createAccount);
    await tester.pumpAndSettle();
    expect(
      (tester.widget<SliverAppBar>(header).title as Text).data,
      'Create account',
    );
    expect(find.text('Create your parent account'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -280));
    await tester.pumpAndSettle();
    expect(tester.getSize(appBar).height, lessThan(expandedHeight));

    await tester.tap(find.text('I already have an account'));
    await tester.pumpAndSettle();
    expect(tester.getSize(appBar).height, expandedHeight);

    for (final systemBack in [false, true]) {
      await tester.tap(createAccount);
      await tester.pumpAndSettle();

      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byType(BackButton));
      }
      await tester.pumpAndSettle();

      expect(
        (tester.widget<SliverAppBar>(header).title as Text).data,
        'Parent sign in',
      );
      expect(createAccount, findsOneWidget);
    }

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to GoalPunch'), findsOneWidget);
  });

  testWidgets('child settings opens the current child QR code', (tester) async {
    const child = Child(id: 'alex-profile', name: 'Alex');
    await auth.signInAnonymously();
    await tester.pumpWidget(
      MaterialApp(
        home: ChildSettingsPage(
          reminderService: GoalReminderService(),
          goals: const [],
          child: child,
          onSignOut: auth.signOut,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reminders'), findsOneWidget);
    final parentsHeading = find.text('Parents');
    final addParent = find.widgetWithText(ListTile, 'Add parent');
    expect(
      tester.getBottomLeft(parentsHeading).dy,
      lessThan(tester.getTopLeft(addParent).dy),
    );
    final pageWidth = tester.getSize(find.byType(Scaffold)).width;
    expect(tester.getSize(addParent).width, pageWidth);
    expect(tester.getSize(find.byType(SwitchListTile)).width, pageWidth);

    await tester.tap(addParent);
    await tester.pumpAndSettle();

    expect(find.text('My QR code'), findsOneWidget);
    expect(
      find.text('Parents can scan this QR code to add you'),
      findsOneWidget,
    );
    final qr = tester.widget<ChildIdQrCode>(find.byType(ChildIdQrCode));
    expect(qr.childId, child.id);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(ChildIdQrCode), findsNothing);
  });

  testWidgets('edit child shares the selected profile QR code in a sheet', (
    tester,
  ) async {
    const alex = Child(id: 'alex-profile', name: 'Alex');
    const sam = Child(id: 'sam-profile', name: 'Sam');
    await tester.pumpWidget(
      MaterialApp(
        home: ManageChildrenPage(
          children: const [alex, sam],
          onSave: (_) async {},
          onReorder: (_) async {},
        ),
      ),
    );

    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();
    expect(find.text('Edit child'), findsOneWidget);
    expect(find.byType(ChildIdQrCode), findsNothing);

    final shareButton = find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Share QR code'),
    );
    await tester.tap(shareButton);
    await tester.pumpAndSettle();

    final codeInSheet = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ChildIdQrCode),
    );
    expect(tester.widget<ChildIdQrCode>(codeInSheet).childId, sam.id);
    final sheetSurface = find
        .ancestor(of: codeInSheet, matching: find.byType(Material))
        .first;
    expect(
      tester.getSize(sheetSurface).width,
      tester.getSize(find.byType(Scaffold)).width,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Edit child'), findsOneWidget);
    expect(find.byType(ChildIdQrCode), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add child'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a new child'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Share QR code'), findsNothing);
  });

  for (final systemBack in [false, true]) {
    testWidgets(
      '${systemBack ? 'system' : 'app bar'} back returns child entry to welcome',
      (tester) async {
        await tester.pumpWidget(const GoalApp());
        await tester.pumpAndSettle();
        await tester.tap(find.text('I’m a child'));
        await tester.pumpAndSettle();
        final header = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
        expect((header.title as Text).data, 'Child sign in');
        expect(
          tester.getSize(find.byType(AppBar)).height,
          greaterThan(kToolbarHeight),
        );
        expect(find.text('Scan QR code'), findsOneWidget);
        expect(find.text('Parent sign-in'), findsNothing);

        if (systemBack) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byType(BackButton));
        }
        await tester.pumpAndSettle();

        expect(find.text('Welcome to GoalPunch'), findsOneWidget);
        expect(find.text('I’m a parent'), findsOneWidget);
        expect(find.text('I’m a child'), findsOneWidget);
        expect(auth.currentUser, isNull);
        expect(auth.signOuts, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
