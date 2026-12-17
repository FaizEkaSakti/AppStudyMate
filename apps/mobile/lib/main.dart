import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';
import 'dashboard_data.dart';
import 'deadline_validation.dart';
import 'error_message.dart';
import 'profile_form.dart';
import 'profile_repository.dart';
import 'profile_validation.dart';
import 'notification_service.dart';
import 'schedule_visibility.dart';
import 'theme/app_theme.dart';

const apiUrl = String.fromEnvironment('API_URL');
const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY',
    defaultValue: 'AIzaSyBsTO332dtvoRfqy321FASqDhTeFzUD6Xc');
const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID',
    defaultValue: '1:185834578847:web:cb2cf16c3fede5f25353aa');
const firebaseAndroidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
const firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '185834578847');
const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID',
    defaultValue: 'appstudymate-13de0');
const firebaseAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN',
    defaultValue: 'appstudymate-13de0.firebaseapp.com');
const firebaseStorageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET',
    defaultValue: 'appstudymate-13de0.firebasestorage.app');
const _weekdays = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogger.error(
      'flutter_framework_error',
      details.exception,
      details.stack ?? StackTrace.current,
    );
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    AppLogger.error('uncaught_async_error', error, stackTrace);
    return false;
  };
  AppLogger.info('app_started');
  runApp(const StudyMateApp());
}

class StudyMateApp extends StatelessWidget {
  const StudyMateApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AppStudyMate',
        theme: appTheme(),
        home: const SessionGate(),
      );
}

class ApiClient {
  ApiClient({http.Client? httpClient, String? apiBaseUrl})
      : _httpClient = httpClient ?? http.Client(),
        _apiBaseUrl = apiBaseUrl ?? apiUrl;

  final http.Client _httpClient;
  final String _apiBaseUrl;
  String? token;
  Map<String, dynamic>? localUser;
  List<Map<String, dynamic>> localUsers = [];
  bool firebaseDisabled = false;
  final Map<String, List<Map<String, dynamic>>> localData = {
    'schedules': [],
    'tasks': [],
    'notes': [],
  };

  Map<String, dynamic> _userData({
    required String id,
    required Object? name,
    required Object? email,
    required Object? nim,
  }) =>
      {'Id': id, 'Name': name, 'Email': email, 'Nim': nim};

  Map<String, dynamic> _firestoreProfileData(Map<String, dynamic> userData) {
    final profile = Map<String, dynamic>.from(userData)..remove('Id');
    return {'UserId': userData['Id'], ...profile};
  }

  Future<Map<String, dynamic>> _firebaseUserData(
    User user, {
    required String fallbackEmail,
  }) async {
    final profile = await _findProfile(user, fallbackEmail);
    return _userData(
      id: user.uid,
      name: profile['Name'] ?? user.displayName ?? 'User',
      email: user.email ?? fallbackEmail,
      nim: profile['Nim'] ?? '',
    );
  }

  Future<void> _persistLocalUser({bool includeUsers = false}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('local_user', jsonEncode(localUser));
    if (includeUsers) {
      await preferences.setString('local_users', jsonEncode(localUsers));
    }
  }

  bool get apiEnabled => _apiBaseUrl.trim().isNotEmpty;
  bool get _hasFirebaseAndroidAppId =>
      firebaseAndroidAppId.startsWith('1:') &&
      firebaseAndroidAppId.contains(':android:');
  bool get firebaseConfigProvided =>
      firebaseApiKey.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      (kIsWeb
          ? firebaseAppId.isNotEmpty
          : defaultTargetPlatform == TargetPlatform.android &&
              _hasFirebaseAndroidAppId);
  bool get firebaseReady =>
      !apiEnabled &&
      !firebaseDisabled &&
      firebaseApiKey.startsWith('AIza') &&
      (kIsWeb
          ? firebaseAppId.startsWith('1:')
          : defaultTargetPlatform == TargetPlatform.android &&
              _hasFirebaseAndroidAppId) &&
      firebaseProjectId.isNotEmpty &&
      !firebaseProjectId.contains('PROJECT_ID') &&
      !firebaseProjectId.contains('nama-project');

  Future<void> init() async {
    if (apiEnabled) return;
    if (!firebaseConfigProvided || firebaseDisabled) {
      await _loadLocalData();
      return;
    }
    if (!firebaseReady) {
      throw Exception(kIsWeb
          ? 'Konfigurasi Firebase Web tidak valid. Gunakan apiKey, appId, dan projectId asli dari Firebase Console.'
          : 'Konfigurasi Firebase Android belum lengkap. Daftarkan aplikasi Android di Firebase Console dan jalankan dengan FIREBASE_ANDROID_APP_ID dari Firebase Console. Jangan gunakan API_URL untuk login Firebase.');
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: const FirebaseOptions(
            apiKey: firebaseApiKey,
            appId: kIsWeb ? firebaseAppId : firebaseAndroidAppId,
            messagingSenderId: firebaseMessagingSenderId,
            projectId: firebaseProjectId,
            authDomain: firebaseAuthDomain,
            storageBucket: firebaseStorageBucket,
          ),
        );
      }
    } catch (exception) {
      throw Exception('Firebase gagal diinisialisasi: $exception');
    }
  }

  Future<void> _loadLocalData() async {
    final preferences = await SharedPreferences.getInstance();
    localUser = null;
    final savedUsers = preferences.getString('local_users');
    if (savedUsers != null) {
      localUsers = (jsonDecode(savedUsers) as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    }
    final savedUser = preferences.getString('local_user');
    if (savedUser != null) {
      localUser = jsonDecode(savedUser) as Map<String, dynamic>;
    }
    for (final type in localData.keys) {
      final savedItems = preferences.getString(type);
      if (savedItems != null) {
        localData[type] = (jsonDecode(savedItems) as List)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
      }
    }
  }

  Future<dynamic> request(String path,
      {String method = 'GET', Map<String, dynamic>? body}) async {
    if (apiEnabled) return _apiRequest(path, method: method, body: body);
    if (!firebaseReady) return localRequest(path, body: body);

    if (path == '/auth/login') {
      final email = body!['Email'] as String? ?? '';
      final password = body['Password'] as String? ?? '';
      final userCredential = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password);
      final user = userCredential.user;
      if (user == null) {
        throw Exception('Firebase tidak mengembalikan user setelah login');
      }
      return {
        'Token': await user.getIdToken() ?? '',
        'User': await _firebaseUserData(user, fallbackEmail: email),
      };
    }

    if (path == '/auth/register') {
      final email = normalizeProfileEmail(body!['Email'] as String?) ?? '';
      final password = body['Password'] as String? ?? '';
      final userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);
      final user = userCredential.user;
      if (user == null) {
        throw Exception(
            'Firebase tidak mengembalikan user setelah pendaftaran');
      }
      final name = normalizeProfileText(body['Name'] as String? ?? 'User');
      final nim = normalizeProfileText(body['Nim']);
      await user.updateDisplayName(name);
      final userData =
          _userData(id: user.uid, name: name, email: email, nim: nim);
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        ..._firestoreProfileData(userData),
        'CreatedAt': FieldValue.serverTimestamp(),
      });
      return {
        'Token': await user.getIdToken() ?? '',
        'User': userData,
      };
    }

    if (path == '/profile' && method == 'PUT') {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Sesi Firebase tidak ditemukan');
      final name = normalizeProfileText(body?['Name']);
      final nim = normalizeProfileText(body?['Nim']);
      await user.updateDisplayName(name);
      final userData = _userData(
        id: user.uid,
        name: name,
        email: user.email ?? '',
        nim: nim,
      );
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set(
            _firestoreProfileData(userData),
            SetOptions(merge: true),
          );
      return userData;
    }

    if (path == '/dashboard') {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) throw Exception('Sesi Firebase tidak ditemukan');
      final tasks = await FirebaseFirestore.instance
          .collection('tasks')
          .where('UserId', isEqualTo: userId)
          .get();
      final schedules = await FirebaseFirestore.instance
          .collection('schedules')
          .where('UserId', isEqualTo: userId)
          .get();
      final notes = await FirebaseFirestore.instance
          .collection('notes')
          .where('UserId', isEqualTo: userId)
          .get();
      return buildMobileDashboard(
        tasks: tasks.docs
            .map((document) => {'Id': document.id, ...document.data()})
            .toList(),
        schedules: schedules.docs
            .map((document) => {'Id': document.id, ...document.data()})
            .toList(),
        totalNotes: notes.size,
        now: DateTime.now(),
      );
    }
    throw Exception('Endpoint tidak tersedia');
  }

  Future<dynamic> _apiRequest(String path,
      {required String method, Map<String, dynamic>? body}) async {
    final endpoint = AppLogger.routeGroup(path);
    final stopwatch = Stopwatch()..start();
    int? statusCode;
    AppLogger.info('api_request_started', context: {
      'endpoint': endpoint,
      'method': method,
    });
    final configuredApiUrl = _apiBaseUrl.trim();
    final baseUrl = configuredApiUrl.endsWith('/')
        ? configuredApiUrl
        : '$configuredApiUrl/';
    try {
      final requestUri = Uri.parse(baseUrl)
          .resolve(path.startsWith('/') ? path.substring(1) : path);
      final headers = <String, String>{'Accept': 'application/json'};
      if (body != null) headers['Content-Type'] = 'application/json';
      if (token != null && !path.startsWith('/auth/')) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await _httpClient
          .send(http.Request(method, requestUri)
            ..headers.addAll(headers)
            ..body = body == null ? '' : jsonEncode(body))
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      statusCode = response.statusCode;
      final result = response.body.isEmpty ? null : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = result is Map<String, dynamic>
            ? result['Message']?.toString()
            : null;
        throw Exception(
            message ?? 'Permintaan API gagal (HTTP ${response.statusCode})');
      }
      AppLogger.info('api_request_succeeded', context: {
        'endpoint': endpoint,
        'method': method,
        'statusCode': response.statusCode,
        'durationMs': stopwatch.elapsedMilliseconds,
      });
      return result;
    } catch (error, stackTrace) {
      AppLogger.error('api_request_failed', error, stackTrace, context: {
        'endpoint': endpoint,
        'method': method,
        if (statusCode != null) 'statusCode': statusCode,
        'durationMs': stopwatch.elapsedMilliseconds,
      });
      rethrow;
    }
  }

  Future<Map<String, dynamic>> firebaseUser() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return {};
    return _firebaseUserData(
      currentUser,
      fallbackEmail: currentUser.email ?? '',
    );
  }

  Future<Map<String, dynamic>> _findProfile(User user, String email) async {
    final byId = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    if (byId.exists) return byId.data() ?? {};
    final byEmail = await FirebaseFirestore.instance
        .collection('users')
        .where('Email', isEqualTo: email)
        .limit(1)
        .get();
    return byEmail.docs.isEmpty ? {} : byEmail.docs.first.data();
  }

  Future<List<dynamic>> list(String path) async {
    if (apiEnabled) {
      final result = await request(path);
      return result as List<dynamic>;
    }
    final type = path.replaceFirst('/', '');
    if (!firebaseReady) return localData[type] ?? [];
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) throw Exception('Sesi Firebase tidak ditemukan');
    final snapshot = await FirebaseFirestore.instance
        .collection(type)
        .where('UserId', isEqualTo: userId)
        .get();
    return snapshot.docs
        .map((document) => {'Id': document.id, ...document.data()})
        .toList();
  }

  Future<void> saveItem(String type, Map<String, dynamic> item,
      {bool isNew = false}) async {
    if (apiEnabled) {
      final body = Map<String, dynamic>.from(item)..remove('Id');
      final path =
          '/$type${isNew ? '' : '/${Uri.encodeComponent(item['Id'].toString())}'}';
      await request(path, method: isNew ? 'POST' : 'PUT', body: body);
      return;
    }
    if (!firebaseReady) {
      final items = localData[type]!;
      final index = items.indexWhere((entry) => entry['Id'] == item['Id']);
      if (index == -1) {
        items.add(item);
      } else {
        items[index] = item;
      }
      await _persistLocal(type);
      return;
    }
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) throw Exception('Sesi Firebase tidak ditemukan');
    await FirebaseFirestore.instance
        .collection(type)
        .doc(item['Id'] as String)
        .set({...item, 'UserId': userId});
  }

  Future<void> deleteItem(String type, String id) async {
    if (apiEnabled) {
      await request('/$type/${Uri.encodeComponent(id)}', method: 'DELETE');
      return;
    }
    if (!firebaseReady) {
      localData[type]!.removeWhere((item) => item['Id'] == id);
      await _persistLocal(type);
      return;
    }
    await FirebaseFirestore.instance.collection(type).doc(id).delete();
  }

  Future<void> _persistLocal(String type) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(type, jsonEncode(localData[type]));
  }

  Future<dynamic> localRequest(String path,
      {Map<String, dynamic>? body}) async {
    if (path == '/profile' && body != null) {
      if (localUser == null) throw Exception('Sesi pengguna tidak ditemukan');
      final updatedUser = {
        ...localUser!,
        'Name': normalizeProfileText(body['Name']),
        'Nim': normalizeProfileText(body['Nim']),
      };
      final userIndex =
          localUsers.indexWhere((account) => account['Id'] == localUser!['Id']);
      if (userIndex != -1) localUsers[userIndex] = updatedUser;
      localUser = updatedUser;
      await _persistLocalUser(includeUsers: true);
      return localUser;
    }
    if (path == '/auth/register') {
      final email = normalizeProfileEmail(body?['Email']) ?? '';
      if (localUsers.any((account) => account['Email'] == email)) {
        throw Exception('Email sudah terdaftar');
      }
      localUser = {
        'Id': 'local-user',
        'Name': body?['Name'] ?? '',
        'Email': email,
        'Nim': body?['Nim'] ?? '',
        'Password': body?['Password'] ?? ''
      };
      localUsers.add(localUser!);
      await _persistLocalUser(includeUsers: true);
      return {'Token': 'local-token', 'User': localUser};
    }
    if (path == '/auth/login') {
      final email = normalizeProfileEmail(body?['Email']);
      final account = localUsers.cast<Map<String, dynamic>?>().firstWhere(
          (item) =>
              item?['Email'] == email && item?['Password'] == body?['Password'],
          orElse: () => null);
      if (account == null) throw Exception('Email atau password salah');
      localUser = account;
      await _persistLocalUser();
      return {'Token': 'local-token', 'User': localUser};
    }
    if (path == '/dashboard') {
      return buildMobileDashboard(
        tasks: localData['tasks']!,
        schedules: localData['schedules']!,
        totalNotes: localData['notes']!.length,
        now: DateTime.now(),
      );
    }
    throw Exception('Data belum tersedia');
  }
}

Future<bool> _syncNotifications(
  ApiClient client, {
  bool requestPermission = false,
}) async {
  try {
    if (!await initializeLocalNotifications()) return false;
    final taskDeadlineRemindersEnabled =
        await areTaskDeadlineRemindersEnabled();
    if (requestPermission) await requestLocalNotificationPermission();
    final tasks = (await client.list('/tasks')).cast<Map<String, dynamic>>();
    final schedules =
        (await client.list('/schedules')).cast<Map<String, dynamic>>();
    await syncLocalNotifications(
      tasks: tasks,
      schedules: schedules,
      taskDeadlineRemindersEnabled: taskDeadlineRemindersEnabled,
    );
    return true;
  } on Exception catch (error, stackTrace) {
    AppLogger.error('notification_sync_failed', error, stackTrace);
    return false;
  }
}

void _queueNotificationSync(
  ApiClient client, {
  bool requestPermission = false,
}) {
  unawaited(
    _syncNotifications(client, requestPermission: requestPermission)
        .then<void>((_) {}),
  );
}

Future<void> _clearNotifications() async {
  try {
    await cancelLocalNotifications();
  } on Exception catch (error, stackTrace) {
    AppLogger.error('notification_clear_failed', error, stackTrace);
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  final client = ApiClient();
  Map<String, dynamic>? user;
  bool loading = true;
  String? startupError;

  String get _userStorageKey => client.apiEnabled ? 'api_user' : 'user';

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    AppLogger.info('session_restore_started');
    try {
      await client.init().timeout(const Duration(seconds: 10));
      final preferences = await SharedPreferences.getInstance();
      if (client.firebaseReady) {
        user = await client.firebaseUser();
        if (user!.isNotEmpty) {
          client.token = await FirebaseAuth.instance.currentUser?.getIdToken();
        }
      } else if (client.apiEnabled) {
        final token = preferences.getString('api_token');
        final savedUser = preferences.getString('api_user');
        if (token != null && savedUser != null) {
          client.token = token;
          user = jsonDecode(savedUser) as Map<String, dynamic>;
        }
      } else if (!client.firebaseReady && client.localUser != null) {
        client.token = 'local-token';
        user = client.localUser;
      } else {
        final token = preferences.getString('token');
        final savedUser = preferences.getString('user');
        if (token != null && savedUser != null) {
          client.token = token;
          user = jsonDecode(savedUser) as Map<String, dynamic>;
        }
      }
      AppLogger.info('session_restore_succeeded', context: {
        'authenticated': user != null,
        'backend': client.apiEnabled
            ? 'api'
            : client.firebaseReady
                ? 'firebase'
                : 'local',
      });
    } catch (exception, stackTrace) {
      AppLogger.error('session_restore_failed', exception, stackTrace);
      startupError = formatErrorMessage(exception);
    }
    if (mounted) setState(() => loading = false);
    if (user != null) {
      _queueNotificationSync(client, requestPermission: true);
    }
  }

  Future<void> login(String email, String password, bool register, String name,
      String nim) async {
    final result = await client.request(
        register ? '/auth/register' : '/auth/login',
        method: 'POST',
        body: register
            ? {'Name': name, 'Email': email, 'Nim': nim, 'Password': password}
            : {'Email': email, 'Password': password});
    client.token = result['Token'] as String;
    user = result['User'] as Map<String, dynamic>;
    final preferences = await SharedPreferences.getInstance();
    final tokenKey = client.apiEnabled ? 'api_token' : 'token';
    final userKey = _userStorageKey;
    await preferences.setString(tokenKey, client.token!);
    await preferences.setString(userKey, jsonEncode(user));
    AppLogger.info('authentication_succeeded',
        context: {'action': register ? 'register' : 'login'});
    if (mounted) setState(() {});
    _queueNotificationSync(client, requestPermission: true);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (startupError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, size: 48, color: coral),
              const SizedBox(height: 16),
              const Text('Firebase belum siap',
                  style: TextStyle(
                      color: ink, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(startupError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted)),
              const SizedBox(height: 20),
              FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      loading = true;
                      startupError = null;
                    });
                    restore();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba lagi')),
            ]),
          ),
        ),
      );
    }
    if (user == null) return LoginPage(onLogin: login);
    return HomePage(
        client: client,
        user: user!,
        onTaskDeadlineRemindersChanged: (enabled) async {
          if (enabled && !await requestLocalNotificationPermission()) {
            return false;
          }
          final previousValue = await areTaskDeadlineRemindersEnabled();
          await setTaskDeadlineRemindersEnabled(enabled);
          if (!await _syncNotifications(client)) {
            await setTaskDeadlineRemindersEnabled(previousValue);
            throw Exception('Pengingat deadline tugas gagal diperbarui.');
          }
          return true;
        },
        onUserUpdated: (updatedUser) async {
          final preferences = await SharedPreferences.getInstance();
          await preferences.setString(_userStorageKey, jsonEncode(updatedUser));
          if (mounted) setState(() => user = updatedUser);
        },
        onLogout: () async {
          if (client.firebaseReady) {
            await FirebaseAuth.instance.signOut();
          } else {
            final preferences = await SharedPreferences.getInstance();
            await preferences.remove('token');
            await preferences.remove('user');
            await preferences.remove('api_token');
            await preferences.remove('api_user');
            await preferences.remove('local_user');
            client.localUser = null;
          }
          await _clearNotifications();
          client.token = null;
          if (mounted) setState(() => user = null);
        });
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({required this.onLogin, super.key});
  final Future<void> Function(String, String, bool, String, String) onLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final nim = TextEditingController();
  final password = TextEditingController();
  bool register = false;
  bool busy = false;
  String? error;

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onLogin(
          email.text, password.text, register, name.text, nim.text);
    } catch (exception, stackTrace) {
      AppLogger.warning(
        'authentication_failed',
        exception,
        stackTrace,
        context: {'action': register ? 'register' : 'login'},
      );
      if (mounted) {
        setState(() => error = formatErrorMessage(exception));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >= 900 && constraints.maxHeight >= 680;
              final intro = Container(
                height: wide ? 560 : null,
                padding: EdgeInsets.all(wide ? 40 : 0),
                decoration: wide
                    ? BoxDecoration(
                        color: teal,
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Column(
                  mainAxisAlignment:
                      wide ? MainAxisAlignment.center : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: wide ? Colors.white : teal,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'S',
                          style: TextStyle(
                            color: wide ? teal : Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Georgia',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'STUDYMATE',
                        style: TextStyle(
                          color: wide ? Colors.white : teal,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ]),
                    SizedBox(height: wide ? 42 : 24),
                    Text(
                      'Ruang belajar,\nlebih tertata.',
                      style: TextStyle(
                        color: wide ? Colors.white : ink,
                        fontSize: wide ? 42 : 32,
                        height: 1.08,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Georgia',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Atur jadwal, tugas, dan catatan dengan tenang.',
                      style: TextStyle(
                        color:
                            wide ? Colors.white.withValues(alpha: 0.78) : muted,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(height: 40),
                      Container(height: 1, color: Colors.white24),
                      const SizedBox(height: 20),
                      const Row(children: [
                        Icon(Icons.auto_awesome_outlined,
                            color: leaf, size: 18),
                        SizedBox(width: 10),
                        Text(
                          'Satu langkah kecil, setiap hari.',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ]),
                    ],
                  ],
                ),
              );

              final form = Container(
                padding: EdgeInsets.all(wide ? 36 : 24),
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      register ? 'Buat akun' : 'Masuk ke akunmu',
                      style: const TextStyle(
                        color: ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Georgia',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      register
                          ? 'Mulai susun kegiatan kuliahmu.'
                          : 'Senang melihatmu kembali.',
                      style: const TextStyle(color: muted, fontSize: 14),
                    ),
                    const SizedBox(height: 26),
                    if (register) ...[
                      field('Nama lengkap', name, 'Nama kamu',
                          icon: Icons.person_outline),
                      field('NIM', nim, '20240001', icon: Icons.badge_outlined),
                    ],
                    field('Email', email, 'nama@email.com',
                        icon: Icons.mail_outline),
                    field('Password', password, 'Minimal 6 karakter',
                        obscure: true, icon: Icons.lock_outline),
                    if (error != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: coral.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error!,
                            style: const TextStyle(color: coral, fontSize: 13),
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: busy ? null : submit,
                        icon: busy
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(register
                                ? Icons.person_add_alt_1
                                : Icons.arrow_forward),
                        label: Text(busy
                            ? 'Memproses...'
                            : register
                                ? 'Buat akun'
                                : 'Masuk'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () => setState(() {
                          register = !register;
                          error = null;
                        }),
                        child: Text(register
                            ? 'Sudah punya akun? Masuk'
                            : 'Belum punya akun? Daftar'),
                      ),
                    ),
                  ],
                ),
              );

              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(wide ? 32 : 20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1080 : 480),
                    child: wide
                        ? Row(
                            children: [
                              Expanded(flex: 11, child: intro),
                              const SizedBox(width: 24),
                              Expanded(flex: 9, child: form),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              intro,
                              const SizedBox(height: 24),
                              form,
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget field(String label, TextEditingController controller, String hint,
          {bool obscure = false, required IconData icon}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: label == 'Email' ? TextInputType.emailAddress : null,
          textInputAction:
              label == 'Password' ? TextInputAction.done : TextInputAction.next,
          autofillHints: label == 'Email'
              ? const [AutofillHints.email]
              : obscure
                  ? const [AutofillHints.password]
                  : null,
          scrollPadding: const EdgeInsets.only(bottom: 24),
          onSubmitted: label == 'Password' && !busy ? (_) => submit() : null,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: Icon(icon, size: 20),
          ),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage(
      {required this.client,
      required this.user,
      required this.onTaskDeadlineRemindersChanged,
      required this.onUserUpdated,
      required this.onLogout,
      super.key});
  final ApiClient client;
  final Map<String, dynamic> user;
  final Future<bool> Function(bool enabled) onTaskDeadlineRemindersChanged;
  final Future<void> Function(Map<String, dynamic> user) onUserUpdated;
  final VoidCallback onLogout;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _navigationItems = [
    (title: 'Dashboard', label: 'Beranda', icon: Icons.grid_view_outlined),
    (title: 'Jadwal', label: 'Jadwal', icon: Icons.calendar_month_outlined),
    (title: 'Tugas', label: 'Tugas', icon: Icons.task_alt_outlined),
    (title: 'Catatan', label: 'Catatan', icon: Icons.sticky_note_2_outlined),
    (title: 'Profil', label: 'Profil', icon: Icons.person_outline),
  ];

  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final titles = _navigationItems.map((item) => item.title).toList();
    final destinations = _navigationItems
        .map((item) =>
            NavigationDestination(icon: Icon(item.icon), label: item.label))
        .toList();
    final railDestinations = _navigationItems
        .map((item) => NavigationRailDestination(
            icon: Icon(item.icon), label: Text(item.label)))
        .toList();
    final firstName =
        (widget.user['Name'] as String? ?? 'Mahasiswa').trim().split(' ').first;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final pages = IndexedStack(
              index: tab,
              children: [
                Dashboard(
                  client: widget.client,
                  user: widget.user,
                  onNavigate: (value) => setState(() => tab = value),
                ),
                DataList(client: widget.client, type: 'schedules'),
                DataList(client: widget.client, type: 'tasks'),
                DataList(client: widget.client, type: 'notes'),
                ProfileForm(
                  user: widget.user,
                  repository: ProfileRepository(request: widget.client.request),
                  canEditEmail: widget.client.apiEnabled,
                  onUserSaved: widget.onUserUpdated,
                  onTaskDeadlineRemindersChanged:
                      widget.onTaskDeadlineRemindersChanged,
                  onLogout: widget.onLogout,
                ),
              ],
            );

            return Row(
              children: [
                if (wide)
                  Container(
                    width: 256,
                    decoration: const BoxDecoration(
                      color: paper,
                      border: Border(right: BorderSide(color: line)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 26, 20, 20),
                          child: Row(children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: teal,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text('S',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'Georgia')),
                            ),
                            const SizedBox(width: 10),
                            const Text('STUDYMATE',
                                style: TextStyle(
                                    color: ink,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800)),
                          ]),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 8, 24, 12),
                          child: Text('MENU UTAMA',
                              style: TextStyle(
                                  color: muted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800)),
                        ),
                        Expanded(
                          child: NavigationRail(
                            extended: true,
                            minExtendedWidth: 256,
                            backgroundColor: paper,
                            selectedIndex: tab,
                            onDestinationSelected: (value) =>
                                setState(() => tab = value),
                            destinations: railDestinations,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                          child: Row(children: [
                            _userAvatar(firstName, radius: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(firstName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: ink,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ]),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 72,
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        decoration: const BoxDecoration(
                          color: paper,
                          border: Border(bottom: BorderSide(color: line)),
                        ),
                        child: Row(children: [
                          Text(titles[tab],
                              style: const TextStyle(
                                  color: ink,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Georgia')),
                          const Spacer(),
                          _userAvatar(firstName, radius: 17),
                          if (!wide) ...[
                            const SizedBox(width: 9),
                            Text(firstName,
                                style: const TextStyle(
                                    color: ink,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ]),
                      ),
                      Expanded(child: pages),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 900
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (value) => setState(() => tab = value),
              destinations: destinations,
            ),
    );
  }

  Widget _userAvatar(String firstName, {required double radius}) =>
      CircleAvatar(
        radius: radius,
        backgroundColor: leaf.withValues(alpha: 0.35),
        child: Text(
          firstName.isEmpty ? 'S' : firstName[0].toUpperCase(),
          style: const TextStyle(color: teal, fontWeight: FontWeight.w800),
        ),
      );
}

class Dashboard extends StatefulWidget {
  const Dashboard(
      {required this.client,
      required this.user,
      required this.onNavigate,
      super.key});
  final ApiClient client;
  final Map<String, dynamic> user;
  final ValueChanged<int> onNavigate;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late Future<dynamic> future;

  @override
  void initState() {
    super.initState();
    future = widget.client.request('/dashboard');
  }

  Future<void> _refresh() async {
    final next = widget.client.request('/dashboard');
    setState(() => future = next);
    try {
      await next;
    } on Exception catch (error, stackTrace) {
      AppLogger.warning('dashboard_refresh_failed', error, stackTrace);
      // The FutureBuilder presents the error state.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
      future: future,
      builder: (context, snapshot) {
        final summary =
            snapshot.data?['Summary'] as Map<String, dynamic>? ?? {};
        final cards = [
          ('Total tugas', summary['TotalTasks'] ?? 0, Icons.checklist, teal),
          (
            'Selesai',
            summary['TotalCompletedTasks'] ?? 0,
            Icons.task_alt,
            const Color(0xff718f50)
          ),
          (
            'Berjalan',
            summary['TotalPendingTasks'] ?? 0,
            Icons.timelapse,
            gold
          ),
          (
            'Terlambat',
            summary['TotalOverdueTasks'] ?? 0,
            Icons.warning_amber_outlined,
            coral
          ),
        ];
        final todaySchedules =
            snapshot.data?['TodaySchedules'] as List<dynamic>? ?? [];
        final upcomingTasks =
            snapshot.data?['UpcomingTasks'] as List<dynamic>? ?? [];
        final firstName = (widget.user['Name'] as String? ?? 'Mahasiswa')
            .trim()
            .split(' ')
            .first;
        final width = MediaQuery.sizeOf(context).width;
        final horizontalPadding = width >= 900 ? 36.0 : 20.0;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    horizontalPadding, 28, horizontalPadding, 40),
                children: [
                  Container(
                    padding: EdgeInsets.all(width >= 600 ? 28 : 22),
                    decoration: BoxDecoration(
                      color: teal,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_todayLabel(),
                                style: const TextStyle(
                                    color: leaf,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            Text('Halo, $firstName.',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: width >= 600 ? 34 : 27,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Georgia')),
                            const SizedBox(height: 8),
                            Text('Mari jaga ritme belajarmu hari ini.',
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    fontSize: 14)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: width >= 600 ? 76 : 54,
                        height: width >= 600 ? 76 : 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: leaf,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.menu_book_rounded,
                            size: width >= 600 ? 36 : 27, color: teal),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 28),
                  _sectionHeading('Aktivitas belajar'),
                  const SizedBox(height: 14),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    _statePanel(
                      icon: Icons.hourglass_top_rounded,
                      title: 'Menyiapkan ringkasan',
                      detail: 'Aktivitasmu akan tampil sebentar lagi.',
                      busy: true,
                    ),
                  if (snapshot.hasError)
                    _statePanel(
                      icon: Icons.cloud_off_outlined,
                      title: 'Data belum dapat dimuat',
                      detail: 'Periksa koneksi, lalu coba muat ulang.',
                      onRetry: _refresh,
                    ),
                  if (snapshot.hasData) ...[
                    LayoutBuilder(builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760 ? 4 : 2;
                      final tileWidth =
                          (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: cards
                            .map((item) => SizedBox(
                                  width: tileWidth,
                                  child: _metricTile(
                                    title: item.$1,
                                    value: item.$2.toString(),
                                    icon: item.$3,
                                    color: item.$4,
                                  ),
                                ))
                            .toList(),
                      );
                    }),
                    const SizedBox(height: 30),
                    _sectionHeading('Jadwal hari ini',
                        action: 'Lihat jadwal',
                        onTap: () => widget.onNavigate(1)),
                    const SizedBox(height: 14),
                    if (todaySchedules.isEmpty)
                      _emptyPanel(
                        icon: Icons.calendar_today_outlined,
                        title: 'Hari ini masih lapang',
                        detail: 'Belum ada jadwal kuliah untuk hari ini.',
                      )
                    else
                      for (final schedule in todaySchedules)
                        _scheduleTile(schedule as Map<String, dynamic>),
                    const SizedBox(height: 28),
                    _sectionHeading('Tugas mendatang',
                        action: 'Lihat tugas',
                        onTap: () => widget.onNavigate(2)),
                    const SizedBox(height: 14),
                    if (upcomingTasks.isEmpty)
                      _emptyPanel(
                        icon: Icons.task_alt_outlined,
                        title: 'Belum ada tenggat dekat',
                        detail: 'Tugas 14 hari ke depan akan tampil di sini.',
                      )
                    else
                      for (final task in upcomingTasks)
                        _taskTile(task as Map<String, dynamic>),
                  ],
                ],
              ),
            ),
          ),
        );
      });

  Widget _sectionHeading(String title, {String? action, VoidCallback? onTap}) =>
      Row(children: [
        Expanded(
          child: Text(title,
              style: const TextStyle(
                  color: ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Georgia')),
        ),
        if (action != null)
          TextButton.icon(
            onPressed: onTap,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 15),
            label: Text(action),
          ),
      ]);

  Widget _metricTile({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: line),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: TextStyle(
                        color: color,
                        fontSize: 23,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Georgia')),
                const SizedBox(height: 4),
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 11)),
              ],
            ),
          ),
        ]),
      );

  BoxDecoration get _dashboardCardDecoration => BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: line),
      );

  Widget _scheduleTile(Map<String, dynamic> schedule) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: _dashboardCardDecoration,
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: leaf.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.schedule_rounded, color: teal, size: 21),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(schedule['CourseName']?.toString() ?? 'Mata kuliah',
                    style: const TextStyle(
                        color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                Text(schedule['Room']?.toString() ?? 'Ruang belum diatur',
                    style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${schedule['StartTime'] ?? '-'}',
              style: const TextStyle(
                  color: teal, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _taskTile(Map<String, dynamic> task) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: _dashboardCardDecoration,
        child: Row(children: [
          Container(
            width: 4,
            height: 42,
            decoration: BoxDecoration(
              color: coral,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task['Title']?.toString() ?? 'Tugas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                Text(formatDate(task['Deadline']),
                    style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(statusLabel(task['Status']),
              style: const TextStyle(
                  color: teal, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _emptyPanel({
    required IconData icon,
    required String title,
    required String detail,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: line),
        ),
        child: Row(children: [
          Icon(icon, color: muted, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: ink, fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(detail,
                    style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
        ]),
      );

  Widget _statePanel({
    required IconData icon,
    required String title,
    required String detail,
    bool busy = false,
    VoidCallback? onRetry,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: line),
        ),
        child: Column(children: [
          if (busy)
            const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5))
          else
            Icon(icon, color: coral, size: 24),
          const SizedBox(height: 12),
          Text(title,
              style: const TextStyle(
                  color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 4),
          Text(detail,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 12)),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('Coba lagi'),
            ),
          ],
        ]),
      );
}

String _todayLabel() {
  const months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  final now = DateTime.now();
  return '${_weekdays[now.weekday - 1]}, ${now.day} ${months[now.month - 1]} ${now.year}';
}

class DataList extends StatefulWidget {
  const DataList({required this.client, required this.type, super.key});
  final ApiClient client;
  final String type;

  @override
  State<DataList> createState() => _DataListState();
}

class _DataListState extends State<DataList> {
  late Future<List<dynamic>> future;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _taskStatusFilter = 'ACTIVE';
  DateTime? _deadlineFrom;
  DateTime? _deadlineTo;
  bool actionInProgress = false;
  Timer? _scheduleRefreshTimer;

  @override
  void initState() {
    super.initState();
    _reload();
    if (widget.type == 'schedules') {
      _scheduleRefreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _scheduleRefreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    future = widget.client.list('/${widget.type}');
  }

  Future<void> _pickDeadlineFilter({required bool isStart}) async {
    final earliestDate = DateTime(2000);
    final latestDate = DateTime(2100, 12, 31);
    final firstDate = isStart ? earliestDate : _deadlineFrom ?? earliestDate;
    final lastDate = isStart ? _deadlineTo ?? latestDate : latestDate;
    final selectedDate = isStart
        ? _deadlineFrom ?? _deadlineTo ?? DateTime.now()
        : _deadlineTo ?? _deadlineFrom ?? DateTime.now();
    final normalizedDate = localDateOnly(selectedDate);
    final initialDate = normalizedDate.isBefore(firstDate)
        ? firstDate
        : normalizedDate.isAfter(lastDate)
            ? lastDate
            : normalizedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: isStart
          ? 'Pilih tanggal mulai tenggat'
          : 'Pilih tanggal akhir tenggat',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _deadlineFrom = localDateOnly(picked);
      } else {
        _deadlineTo = localDateOnly(picked);
      }
    });
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _taskStatusFilter = 'ACTIVE';
      _deadlineFrom = null;
      _deadlineTo = null;
    });
  }

  Future<void> _performAction(
      Future<void> Function() action, String successMessage) async {
    setState(() => actionInProgress = true);
    try {
      await action();
    } on Exception catch (error, stackTrace) {
      AppLogger.warning('data_action_failed', error, stackTrace, context: {
        'type': AppLogger.routeGroup(widget.type),
      });
      if (mounted) _showError(error);
      return;
    } finally {
      if (mounted) setState(() => actionInProgress = false);
    }
    if (mounted) {
      setState(_reload);
      _showMessage(successMessage);
      if (widget.type == 'tasks' || widget.type == 'schedules') {
        _queueNotificationSync(widget.client);
      }
    }
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ItemForm(
        type: widget.type,
        item: item,
        onSave: (result) => _performAction(
          () =>
              widget.client.saveItem(widget.type, result, isNew: item == null),
          '${_typeLabel()} berhasil ${item == null ? 'ditambahkan' : 'diperbarui'}.',
        ),
      ),
    );
  }

  Future<void> _completeTask(Map<String, dynamic> item) async {
    final completedTask = Map<String, dynamic>.from(item)..['Status'] = 'DONE';
    await _performAction(
      () => widget.client.saveItem('tasks', completedTask),
      'Tugas berhasil diselesaikan.',
    );
  }

  Future<void> _delete(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Hapus data?'),
        content: const Text('Data yang dihapus tidak dapat dikembalikan.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performAction(
      () => widget.client.deleteItem(widget.type, id),
      '${_typeLabel()} berhasil dihapus.',
    );
  }

  String _typeLabel() => switch (widget.type) {
        'schedules' => 'Jadwal',
        'tasks' => 'Tugas',
        'notes' => 'Catatan',
        _ => 'Data',
      };

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _showError(Exception error) {
    final message = formatErrorMessage(error).trim();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message.isEmpty ? 'Permintaan gagal. Coba lagi.' : message),
    ));
  }

  Future<void> _showDetails(Map<String, dynamic> item) async {
    final isTask = widget.type == 'tasks';
    final isNote = widget.type == 'notes';
    final title =
        item[isTask || isNote ? 'Title' : 'CourseName']?.toString() ?? '';
    final isDone = item['Status'] == 'DONE';
    final isInProgress = false;
    final taskInfoTitle = isDone
        ? 'Tugas sudah dikerjakan'
        : isInProgress
            ? 'Tugas sedang dikerjakan'
            : 'Tugas belum dikerjakan';
    final taskInfoDetail = isDone
        ? 'Tugas ini telah ditandai selesai.'
        : isInProgress
            ? 'Progres tugas ini sedang berjalan.'
            : 'Tugas ini masih perlu diselesaikan.';
    final taskInfoColor = isDone
        ? teal
        : isInProgress
            ? gold
            : coral;
    final taskInfoIcon = isDone
        ? Icons.check_circle_outline
        : isInProgress
            ? Icons.pending_outlined
            : Icons.radio_button_unchecked;

    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 620),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                decoration: const BoxDecoration(
                  color: teal,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
                ),
                child: Row(children: [
                  Icon(
                    isTask ? Icons.task_alt_rounded : Icons.event_note_rounded,
                    color: leaf,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isTask
                          ? 'Detail tugas'
                          : isNote
                              ? 'Detail catatan'
                              : 'Detail jadwal',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ]),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              color: ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Georgia')),
                      const SizedBox(height: 18),
                      if (isTask) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: line),
                          ),
                          child: Row(children: [
                            Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: coral,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.event_available_outlined,
                                  color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('TENGGAT TUGAS',
                                      style: TextStyle(
                                          color: muted,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 5),
                                  Text(formatDate(item['Deadline']),
                                      style: const TextStyle(
                                          color: ink,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: paper,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: line),
                          ),
                          child: Row(children: [
                            const Icon(Icons.flag_outlined,
                                color: teal, size: 19),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text('STATUS',
                                  style: TextStyle(
                                      color: muted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: leaf.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(statusLabel(item['Status']),
                                  style: const TextStyle(
                                      color: teal,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: taskInfoColor.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: taskInfoColor.withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(taskInfoIcon,
                                  color: taskInfoColor, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(taskInfoTitle,
                                        style: TextStyle(
                                            color: taskInfoColor,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text(taskInfoDetail,
                                        style: const TextStyle(
                                            color: ink, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: paper,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(children: [
                                Icon(Icons.notes_rounded,
                                    color: teal, size: 18),
                                SizedBox(width: 8),
                                Text('DESKRIPSI',
                                    style: TextStyle(
                                        color: muted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800)),
                              ]),
                              const SizedBox(height: 10),
                              Text(
                                (item['Description']
                                            ?.toString()
                                            .trim()
                                            .isNotEmpty ??
                                        false)
                                    ? item['Description'].toString()
                                    : 'Belum ada deskripsi untuk tugas ini.',
                                style: const TextStyle(
                                    color: ink, fontSize: 14, height: 1.45),
                              ),
                            ],
                          ),
                        ),
                      ] else if (isNote) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(children: [
                                Icon(Icons.notes_rounded,
                                    color: teal, size: 18),
                                SizedBox(width: 8),
                                Text('ISI CATATAN',
                                    style: TextStyle(
                                        color: muted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800)),
                              ]),
                              const SizedBox(height: 10),
                              Text(
                                item['Content']?.toString() ?? '',
                                style: const TextStyle(
                                    color: ink, fontSize: 14, height: 1.45),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: line),
                          ),
                          child: Row(children: [
                            Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: teal,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.calendar_month_rounded,
                                  color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('HARI & WAKTU',
                                      style: TextStyle(
                                          color: muted,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 5),
                                  Text(item['Day']?.toString() ?? '-',
                                      style: const TextStyle(
                                          color: ink,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item['StartTime'] ?? '-'} - ${item['EndTime'] ?? '-'}',
                                    style: const TextStyle(
                                        color: teal,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(builder: (context, constraints) {
                          final stacked = constraints.maxWidth < 360;
                          final tileWidth = stacked
                              ? constraints.maxWidth
                              : (constraints.maxWidth - 12) / 2;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _ScheduleDetailCard(
                                width: tileWidth,
                                icon: Icons.person_outline,
                                label: 'DOSEN',
                                value: item['Lecturer']?.toString() ?? '-',
                              ),
                              _ScheduleDetailCard(
                                width: tileWidth,
                                icon: Icons.location_on_outlined,
                                label: 'RUANGAN',
                                value: item['Room']?.toString() ?? '-',
                              ),
                            ],
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              if (isTask)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        unawaited(_completeTask(item));
                      },
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Selesai'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: Semantics(
              liveRegion: true,
              label: 'Memuat data',
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Memuat data...'),
                ],
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                      'Data gagal dimuat. Periksa koneksi API lalu coba lagi.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(_reload),
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
          );
        }
        final loadedItems = snapshot.data ?? [];
        final now = DateTime.now();
        final items = loadedItems.cast<Map<String, dynamic>>().where((item) {
          if (widget.type == 'schedules' && !isScheduleVisible(item, now)) {
            return false;
          }
          if (widget.type == 'tasks') {
            final status = item['Status']?.toString() ?? 'TODO';
            if (_taskStatusFilter == 'ACTIVE' && status == 'DONE') {
              return false;
            }
            if (_taskStatusFilter == 'DONE' && status != 'DONE') {
              return false;
            }
            if (_deadlineFrom != null || _deadlineTo != null) {
              final parsedDeadline =
                  DateTime.tryParse(item['Deadline']?.toString() ?? '');
              if (parsedDeadline == null) return false;
              final deadline = localDateOnly(parsedDeadline);
              if (_deadlineFrom != null && deadline.isBefore(_deadlineFrom!)) {
                return false;
              }
              if (_deadlineTo != null && deadline.isAfter(_deadlineTo!)) {
                return false;
              }
            }
          }
          if (_searchQuery.isEmpty) return true;
          final searchable = switch (widget.type) {
            'tasks' => '${item['Title'] ?? ''} ${item['Description'] ?? ''}',
            'schedules' =>
              '${item['CourseName'] ?? ''} ${item['Lecturer'] ?? ''} ${item['Room'] ?? ''}',
            _ => '${item['Title'] ?? ''} ${item['Content'] ?? ''}',
          };
          return searchable.toLowerCase().contains(_searchQuery.toLowerCase());
        }).toList();
        final hasActiveFilters = _searchQuery.isNotEmpty ||
            (widget.type == 'tasks' &&
                (_taskStatusFilter != 'ACTIVE' ||
                    _deadlineFrom != null ||
                    _deadlineTo != null));
        return Stack(children: [
          ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (value) =>
                      setState(() => _searchQuery = value.trim()),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: widget.type == 'tasks'
                        ? 'Cari judul atau deskripsi tugas'
                        : widget.type == 'schedules'
                            ? 'Cari mata kuliah, dosen, atau ruang'
                            : 'Cari judul atau isi catatan',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.clear),
                          ),
                  ),
                ),
                if (widget.type == 'tasks') ...[
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'ALL', label: Text('Semua')),
                      ButtonSegment(value: 'ACTIVE', label: Text('Aktif')),
                      ButtonSegment(value: 'DONE', label: Text('Selesai')),
                    ],
                    selected: {_taskStatusFilter},
                    onSelectionChanged: (selection) =>
                        setState(() => _taskStatusFilter = selection.first),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickDeadlineFilter(isStart: true),
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(_deadlineFrom == null
                            ? 'Dari tenggat'
                            : 'Dari ${formatDate(_deadlineFrom)}'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickDeadlineFilter(isStart: false),
                        icon: const Icon(Icons.event_outlined),
                        label: Text(_deadlineTo == null
                            ? 'Sampai tenggat'
                            : 'Sampai ${formatDate(_deadlineTo)}'),
                      ),
                      if (_deadlineFrom != null || _deadlineTo != null)
                        TextButton.icon(
                          onPressed: () => setState(() {
                            _deadlineFrom = null;
                            _deadlineTo = null;
                          }),
                          icon: const Icon(Icons.clear),
                          label: const Text('Hapus rentang'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Center(
                      child: Column(
                        children: [
                          Text(
                            loadedItems.isEmpty && !hasActiveFilters
                                ? 'Belum ada data'
                                : 'Tidak ada data yang cocok dengan pencarian/filter.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: muted),
                          ),
                          if (hasActiveFilters)
                            TextButton(
                              onPressed: _clearFilters,
                              child: const Text('Hapus pencarian dan filter'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ...items.map((item) {
                  final data = item;
                  final title = data['Title'] ?? data['CourseName'] ?? 'Item';
                  final detail = widget.type == 'tasks'
                      ? '${data['Description'] ?? ''}\nDeadline: ${formatDate(data['Deadline'])} - ${statusLabel(data['Status'])}'
                      : widget.type == 'notes'
                          ? data['Content'] ?? ''
                          : '${data['Day'] ?? ''} | ${data['StartTime'] ?? ''}-${data['EndTime'] ?? ''} | ${data['Room'] ?? ''}';
                  return Card(
                      color: paper,
                      child: ListTile(
                        isThreeLine: widget.type == 'tasks',
                        title: Text(title.toString(),
                            style: const TextStyle(
                                color: ink, fontWeight: FontWeight.w700)),
                        subtitle: Text(detail.toString(),
                            maxLines: 3, overflow: TextOverflow.ellipsis),
                        onTap: () => _showDetails(data),
                        leading: Icon(
                            widget.type == 'tasks'
                                ? Icons.check_circle_outline
                                : widget.type == 'notes'
                                    ? Icons.notes_outlined
                                    : Icons.schedule,
                            color: teal),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.type == 'tasks' &&
                                data['Status'] != 'DONE')
                              FilledButton.icon(
                                onPressed: actionInProgress
                                    ? null
                                    : () => _completeTask(data),
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('Selesai'),
                              ),
                            PopupMenuButton<String>(
                              enabled: !actionInProgress,
                              onSelected: (action) {
                                if (action == 'details') {
                                  _showDetails(data);
                                } else if (action == 'edit') {
                                  _edit(data);
                                } else {
                                  _delete(data['Id'].toString());
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                    value: 'details',
                                    child: Text('Lihat detail')),
                                const PopupMenuItem(
                                    value: 'edit', child: Text('Edit')),
                                const PopupMenuItem(
                                    value: 'delete', child: Text('Hapus')),
                              ],
                            ),
                          ],
                        ),
                      ));
                }),
              ]),
          Positioned(
              right: 20,
              bottom: 20,
              child: FloatingActionButton.extended(
                  onPressed: actionInProgress ? null : () => _edit(),
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add),
                  label: Text(widget.type == 'schedules'
                      ? 'Jadwal'
                      : widget.type == 'tasks'
                          ? 'Tugas'
                          : 'Catatan'))),
          if (actionInProgress)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Semantics(
                liveRegion: true,
                label: 'Menyimpan perubahan',
                child: const LinearProgressIndicator(),
              ),
            ),
        ]);
      });
}

class _ScheduleDetailCard extends StatelessWidget {
  const _ScheduleDetailCard({
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
  });

  final double width;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: teal, size: 17),
              const SizedBox(width: 7),
              Text(label,
                  style: const TextStyle(
                      color: muted, fontSize: 10, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 9),
            Text(value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: ink, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

String formatDate(dynamic value) {
  if (value == null || value.toString().isEmpty) return '-';
  final date = DateTime.tryParse(value.toString());
  if (date == null) return value.toString();
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

String statusLabel(dynamic value) => switch (value) {
      'DONE' => 'Selesai',
      'IN_PROGRESS' => 'Belum dikerjakan',
      _ => 'Belum dikerjakan',
    };

class ItemForm extends StatefulWidget {
  const ItemForm({required this.type, this.item, this.onSave, super.key});
  final String type;
  final Map<String, dynamic>? item;
  final Future<void> Function(Map<String, dynamic> item)? onSave;

  @override
  State<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<ItemForm> {
  late final Map<String, TextEditingController> fields;
  late String status;
  DateTime? deadline;
  String? selectedDay;
  TimeOfDay? startTime;
  TimeOfDay? endTime;
  String? formError;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item ?? {};
    fields = {
      for (final key in widget.type == 'schedules'
          ? ['CourseName', 'Lecturer', 'Room']
          : widget.type == 'tasks'
              ? ['Title', 'Description']
              : ['Title', 'Content'])
        key: TextEditingController(text: item[key]?.toString() ?? '')
    };
    final savedStatus = item['Status']?.toString();
    status = savedStatus == 'DONE' ? 'DONE' : 'TODO';
    deadline = DateTime.tryParse(item['Deadline']?.toString() ?? '');
    final savedDay = item['Day']?.toString();
    selectedDay = _weekdays.contains(savedDay) ? savedDay : null;
    startTime = _parseTime(item['StartTime']?.toString());
    endTime = _parseTime(item['EndTime']?.toString());
  }

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> pickDeadline() async {
    final today = localDateOnly(DateTime.now());
    final selectedDeadline = deadline;
    final initialDate = selectedDeadline != null &&
            !isDeadlineBeforeToday(selectedDeadline, today)
        ? localDateOnly(selectedDeadline)
        : today;
    final picked = await showDatePicker(
        context: context,
        initialDate: initialDate,
        firstDate: today,
        lastDate: DateTime.now().add(const Duration(days: 3650)));
    if (picked != null) setState(() => deadline = picked);
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (isStart ? startTime : endTime) ??
          (isStart
              ? const TimeOfDay(hour: 8, minute: 0)
              : const TimeOfDay(hour: 9, minute: 0)),
      helpText: isStart ? 'Pilih jam mulai' : 'Pilih jam selesai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        startTime = picked;
      } else {
        endTime = picked;
      }
      formError = null;
    });
  }

  Future<void> submit() async {
    if (isSaving) return;

    final hasEmptyField =
        fields.values.any((controller) => controller.text.trim().isEmpty);
    if (hasEmptyField) {
      setState(() => formError = 'Lengkapi semua informasi terlebih dahulu.');
      return;
    }

    if (widget.type == 'schedules') {
      if (selectedDay == null || startTime == null || endTime == null) {
        setState(() => formError = 'Pilih hari serta jam mulai dan selesai.');
        return;
      }
      final startMinutes = startTime!.hour * 60 + startTime!.minute;
      final endMinutes = endTime!.hour * 60 + endTime!.minute;
      if (endMinutes <= startMinutes) {
        setState(() => formError = 'Jam selesai harus setelah jam mulai.');
        return;
      }
    }
    if (widget.type == 'tasks' && deadline == null) {
      setState(() => formError = 'Pilih tenggat tugas terlebih dahulu.');
      return;
    }
    if (widget.type == 'tasks' &&
        isDeadlineBeforeToday(deadline!, DateTime.now())) {
      final originalDeadline =
          DateTime.tryParse(widget.item?['Deadline']?.toString() ?? '');
      if (originalDeadline == null ||
          !isSameLocalDate(deadline!, originalDeadline)) {
        setState(() => formError = 'Tenggat tugas tidak boleh di masa lalu.');
        return;
      }
    }

    final item = {
      for (final entry in fields.entries) entry.key: entry.value.text.trim(),
      'Id': widget.item?['Id'] ??
          '${widget.type}-${DateTime.now().microsecondsSinceEpoch}'
    };
    if (widget.type == 'schedules') {
      item['Day'] = selectedDay!;
      item['StartTime'] = _formatTime(startTime!);
      item['EndTime'] = _formatTime(endTime!);
    }
    if (widget.type == 'tasks') {
      item['Status'] = status;
      item['Deadline'] = deadline!.toIso8601String();
    }
    final onSave = widget.onSave;
    if (onSave == null) {
      Navigator.pop(context, item);
      return;
    }

    setState(() => isSaving = true);
    try {
      await onSave(item);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.type == 'schedules'
        ? 'jadwal'
        : widget.type == 'tasks'
            ? 'tugas'
            : 'catatan';
    final title = '${widget.item == null ? 'Tambah' : 'Edit'} $label';
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 15, 12, 15),
              decoration: const BoxDecoration(
                color: teal,
                borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
              ),
              child: Row(children: [
                Icon(
                  widget.type == 'schedules'
                      ? Icons.calendar_month_outlined
                      : widget.type == 'tasks'
                          ? Icons.task_alt_outlined
                          : Icons.sticky_note_2_outlined,
                  color: leaf,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(
                        widget.type == 'schedules'
                            ? 'Atur waktu dan detail perkuliahan.'
                            : widget.type == 'tasks'
                                ? 'Catat tenggat dan progres tugas.'
                                : 'Simpan materi pentingmu.',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: isSaving ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.type == 'schedules') ...[
                      _formSectionLabel('INFORMASI KULIAH'),
                      const SizedBox(height: 12),
                    ],
                    ...fields.entries.map((entry) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextField(
                            controller: entry.value,
                            textInputAction: entry.key == 'Description' ||
                                    entry.key == 'Content'
                                ? TextInputAction.newline
                                : TextInputAction.next,
                            scrollPadding: const EdgeInsets.only(bottom: 100),
                            onChanged: (_) {
                              if (formError != null) {
                                setState(() => formError = null);
                              }
                            },
                            maxLines: entry.key == 'Description' ||
                                    entry.key == 'Content'
                                ? 3
                                : 1,
                            decoration: InputDecoration(
                              labelText: fieldLabel(entry.key),
                              hintText: _fieldHint(entry.key),
                              alignLabelWithHint: entry.key == 'Description' ||
                                  entry.key == 'Content',
                              prefixIcon: entry.key == 'CourseName'
                                  ? const Icon(Icons.menu_book_outlined)
                                  : entry.key == 'Lecturer'
                                      ? const Icon(Icons.person_outline)
                                      : entry.key == 'Room'
                                          ? const Icon(
                                              Icons.location_on_outlined)
                                          : null,
                            ),
                          ),
                        )),
                    if (widget.type == 'schedules') ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedDay,
                        decoration: const InputDecoration(
                          labelText: 'Hari kuliah',
                          prefixIcon: Icon(Icons.today_outlined),
                        ),
                        items: _weekdays
                            .map((day) =>
                                DropdownMenuItem(value: day, child: Text(day)))
                            .toList(),
                        onChanged: (value) => setState(() {
                          selectedDay = value;
                          formError = null;
                        }),
                      ),
                      const SizedBox(height: 14),
                      _formSectionLabel('WAKTU KULIAH'),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: _timeField(
                            label: 'Mulai',
                            value: startTime,
                            onTap: () => _pickTime(isStart: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _timeField(
                            label: 'Selesai',
                            value: endTime,
                            onTap: () => _pickTime(isStart: false),
                          ),
                        ),
                      ]),
                    ],
                    if (widget.type == 'tasks') ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_outlined, color: teal),
                        title: const Text('Tenggat'),
                        subtitle: Text(deadline == null
                            ? 'Pilih tanggal'
                            : formatDate(deadline)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: pickDeadline,
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: status,
                        decoration: const InputDecoration(
                            labelText: 'Status',
                            prefixIcon: Icon(Icons.flag_outlined)),
                        items: const [
                          DropdownMenuItem(
                              value: 'TODO', child: Text('Belum dikerjakan')),
                          DropdownMenuItem(
                              value: 'DONE', child: Text('Selesai')),
                        ],
                        onChanged: (value) =>
                            setState(() => status = value ?? 'TODO'),
                      ),
                    ],
                    if (formError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: coral.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          const Icon(Icons.info_outline,
                              color: coral, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(formError!,
                                style: const TextStyle(
                                    color: coral, fontSize: 12)),
                          ),
                        ]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: line),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: isSaving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 17),
                    label: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: isSaving ? null : submit,
                    icon: isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check, size: 18),
                    label: Text(isSaving ? 'Menyimpan...' : 'Simpan'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formSectionLabel(String label) => Align(
        alignment: Alignment.centerLeft,
        child: Text(label,
            style: const TextStyle(
                color: muted, fontSize: 10, fontWeight: FontWeight.w800)),
      );

  Widget _timeField({
    required String label,
    required TimeOfDay? value,
    required VoidCallback onTap,
  }) =>
      Semantics(
        button: true,
        label:
            '$label ${value == null ? 'belum dipilih' : value.format(context)}',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: const Icon(Icons.access_time),
              suffixIcon: const Icon(Icons.arrow_drop_down),
            ),
            child: Text(
              value == null ? 'Pilih jam' : _formatTime(value),
              style: TextStyle(
                  color: value == null ? muted : ink,
                  fontSize: 14,
                  fontWeight:
                      value == null ? FontWeight.w400 : FontWeight.w600),
            ),
          ),
        ),
      );

  String _fieldHint(String key) => switch (key) {
        'CourseName' => 'Contoh: Pemrograman Mobile',
        'Lecturer' => 'Nama dosen pengampu',
        'Room' => 'Contoh: Lab 2',
        'Title' => 'Tulis judul singkat',
        'Description' => 'Tambahkan detail jika diperlukan',
        'Content' => 'Tulis isi catatanmu',
        _ => '',
      };

  TimeOfDay? _parseTime(String? value) {
    if (value == null) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return null;
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

String fieldLabel(String key) => switch (key) {
      'CourseName' => 'Mata kuliah',
      'Lecturer' => 'Dosen',
      'Day' => 'Hari',
      'StartTime' => 'Jam mulai',
      'EndTime' => 'Jam selesai',
      'Room' => 'Ruangan',
      'Description' => 'Deskripsi',
      'Content' => 'Isi catatan',
      _ => 'Judul',
    };
