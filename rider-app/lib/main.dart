import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'dispatch_invitation.dart';
import 'release_configuration.dart';
import 'account_closure.dart';

import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const apiBase = String.fromEnvironment('API_BASE_URL');
const allowProductionApi = bool.fromEnvironment('ALLOW_PRODUCTION_API');
// Test builds may opt into the APNs sandbox explicitly; production builds
// must pass --dart-define=APNS_SANDBOX=false.
const apnsSandbox = bool.fromEnvironment('APNS_SANDBOX', defaultValue: true);
const testLocationMode =
    kDebugMode && bool.fromEnvironment('TEST_LOCATION_MODE');
const _testLatitude = 30.5;
const _testLongitude = 114.3;
const legalConfiguration = LegalConfiguration.fromEnvironment();
const apiConfiguration = ApiConfiguration(
  baseUrl: apiBase,
  isRelease: kReleaseMode,
  allowProduction: allowProductionApi,
);
const red = Color(0xffd92828);
const riderGreen = Color(0xff23834d);

class RiderLocationDiagnostics {
  static int _sequence = 0;

  static String newTraceId() =>
      '${DateTime.now().toUtc().microsecondsSinceEpoch}-${++_sequence}';

  static void record(
    String event, {
    String? traceId,
    Map<String, Object?> details = const {},
  }) {
    if (!kDebugMode) return;
    debugPrint(
      'RIDER_LOCATION_DIAG ${jsonEncode({'tsUtc': DateTime.now().toUtc().toIso8601String(), 'eventId': newTraceId(), 'traceId': traceId, 'event': event, ...details})}',
    );
  }
}

bool get apiConfigurationValid {
  return apiConfiguration.isValid;
}

void main() => runApp(const RiderApp());

class ApiException implements Exception {
  const ApiException(this.message, {this.code});
  final String message;
  final int? code;
  bool get isAuthenticationFailure => code == 401 || code == 403;

  @override
  String toString() => 'Exception: $message';
}

class Api {
  static Future<Map<String, dynamic>> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? locationTraceId,
    int? locationAttempt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('rider_token');
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final uri = Uri.parse('$apiBase$path');
    try {
      if (locationTraceId != null) {
        RiderLocationDiagnostics.record(
          'location.upload.request',
          traceId: locationTraceId,
          details: {'path': path, 'attempt': locationAttempt},
        );
      }
      final response = method == 'POST'
          ? await http
                .post(uri, headers: headers, body: jsonEncode(body ?? {}))
                .timeout(const Duration(seconds: 15))
          : await http
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          '请求失败（HTTP ${response.statusCode}），请检查网络或重新登录',
          code: response.statusCode,
        );
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final appCode = data['code'] ?? response.statusCode;
      if (locationTraceId != null) {
        RiderLocationDiagnostics.record(
          'location.upload.response',
          traceId: locationTraceId,
          details: {
            'attempt': locationAttempt,
            'httpStatus': response.statusCode,
            'appCode': appCode,
          },
        );
      }
      if (appCode != 200) {
        throw ApiException(
          data['message']?.toString() ?? '请求失败',
          code: appCode is int ? appCode : null,
        );
      }
      return (data['data'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{};
    } catch (error) {
      if (locationTraceId != null) {
        RiderLocationDiagnostics.record(
          'location.upload.failure',
          traceId: locationTraceId,
          details: {'attempt': locationAttempt, 'reason': error.toString()},
        );
      }
      rethrow;
    }
  }
}

class _ApiRiderClosureGateway implements RiderClosureGateway {
  @override
  Future<List<String>> checkEligibility() async {
    final result = await Api.call('/api/rider/account-closure/eligibility');
    return (result['blockers'] as List? ?? const [])
        .map((item) => '$item')
        .toList();
  }

  @override
  Future<void> sendVerificationCode() async {
    await Api.call('/api/rider/account-closure/send-code', method: 'POST');
  }

  @override
  Future<String> submit({
    required String code,
    required String idempotencyKey,
  }) async {
    final result = await Api.call(
      '/api/rider/account-closure/requests',
      method: 'POST',
      body: {'code': code, 'idempotencyKey': idempotencyKey},
    );
    return result['requestId']?.toString() ?? '';
  }
}

class RiderApp extends StatelessWidget {
  const RiderApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '快兔配送',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: riderGreen),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xfff6faf7),
    ),
    home: const PrivacyGate(
      configuration: legalConfiguration,
      child: _ConfiguredEntry(),
    ),
  );
}

class _ConfiguredEntry extends StatelessWidget {
  const _ConfiguredEntry();

  @override
  Widget build(BuildContext context) =>
      apiConfigurationValid ? const EntryPage() : const _ApiConfigurationPage();
}

class PrivacyConsent {
  static const preferenceKey = 'rider_legal_consent';

  static Future<bool> isCurrent(LegalConfiguration configuration) async {
    final prefs = await SharedPreferences.getInstance();
    return configuration.isConfigured &&
        prefs.getString(preferenceKey) == configuration.consentIdentity;
  }
}

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key, this.configuration = legalConfiguration});
  final LegalConfiguration configuration;

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      TextButton(
        onPressed: () => _open(context, '隐私政策', configuration.privacyUrl),
        child: Text(configuration.testDraft ? '隐私政策（测试草稿）' : '隐私政策'),
      ),
      TextButton(
        onPressed: () => _open(context, '用户服务协议', configuration.termsUrl),
        child: Text(configuration.testDraft ? '用户协议（测试草稿）' : '用户服务协议'),
      ),
    ],
  );

  Future<void> _open(BuildContext context, String title, String url) async {
    if (!LegalConfiguration.validUrl(url)) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: const Text('尚未配置经确认的 App 正式文档。不能将小程序政策或占位内容作为同意依据。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
      return;
    }
    try {
      final opened = await const MethodChannel('kuaintu_rider/permissions')
          .invokeMethod<bool>('openLegalDocument', {'url': url});
      if (opened != true) throw Exception('无法打开浏览器');
    } catch (_) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SelectableText('无法打开文档，请使用浏览器访问：\n$url'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    }
  }
}

/// No login, API request or location subscription is mounted before consent.
class PrivacyGate extends StatefulWidget {
  const PrivacyGate({
    super.key,
    required this.configuration,
    required this.child,
  });
  final LegalConfiguration configuration;
  final Widget child;

  @override
  State<PrivacyGate> createState() => _PrivacyGateState();
}

class _PrivacyGateState extends State<PrivacyGate> {
  bool checking = true, accepted = false, refused = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final current = await PrivacyConsent.isCurrent(widget.configuration);
    if (!current) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('rider_online_desired') == true) {
        await prefs.setBool('rider_offline_pending', true);
      }
      await prefs.setBool('rider_online_desired', false);
      await prefs.remove('rider_location_consent');
      if (Platform.isAndroid) {
        try {
          await const MethodChannel('kuaintu_rider/permissions')
              .invokeMethod<void>('stopNativeLocationService');
        } catch (_) {
          // No service is started, even when the native bridge is unavailable.
        }
      }
    }
    if (mounted) {
      setState(() {
        checking = false;
        accepted = current;
      });
    }
  }

  Future<void> _accept() async {
    if (!widget.configuration.isConfigured) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      PrivacyConsent.preferenceKey,
      widget.configuration.consentIdentity,
    );
    if (mounted) setState(() => accepted = true);
  }

  @override
  Widget build(BuildContext context) {
    if (checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (accepted) return widget.child;
    return Scaffold(
      appBar: AppBar(title: const Text('隐私与服务协议')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('请先阅读隐私政策与用户服务协议，自主决定是否同意。'),
          if (widget.configuration.testDraft)
            const MaterialBanner(
              content: Text('测试草稿，非正式发布版本。仅供内部测试，请勿作为正式法律文件使用。'),
              actions: [SizedBox.shrink()],
            ),
          LegalLinks(configuration: widget.configuration),
          if (!widget.configuration.isConfigured)
            const Text('法律文档尚未配置，当前不能登录或上线。'),
          if (refused) const Text('你已拒绝，本次不会进入登录或启动定位。仍可查看上述文档。'),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: widget.configuration.isConfigured ? _accept : null,
            child: const Text('同意并继续'),
          ),
          TextButton(
            onPressed: () => setState(() => refused = true),
            child: const Text('不同意'),
          ),
        ],
      ),
    );
  }
}

class _ApiConfigurationPage extends StatelessWidget {
  const _ApiConfigurationPage();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('测试服务未配置。此版本不会连接业务接口。', textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}

class EntryPage extends StatefulWidget {
  const EntryPage({super.key});
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  bool checking = true;
  String message = '';
  bool retryable = false;
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      checking = true;
      retryable = false;
      message = '';
    });
    final p = await SharedPreferences.getInstance();
    final token = p.getString('rider_token');
    if (token != null && token.isNotEmpty) {
      try {
        final profile = await Api.call('/api/user/me');
        if (profile['role'] != 'rider') {
          throw const ApiException('该手机号尚未开通骑手权限，请联系运营人员', code: 403);
        }
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const Dashboard()),
          );
        }
        return;
      } catch (error) {
        if (error is ApiException && error.isAuthenticationFailure) {
          await _discardRiderSession(token);
          message = error.code == 401 ? '登录状态已失效，请重新登录' : error.message;
        } else {
          // A network/server failure does not prove that the saved token expired.
          retryable = true;
          message = '暂时无法验证登录状态，请检查网络后重试';
        }
      }
    }
    if (mounted) setState(() => checking = false);
  }

  @override
  Widget build(BuildContext context) => checking
      ? const Scaffold(
          body: Center(child: CircularProgressIndicator(color: red)),
        )
      : retryable
      ? Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _check, child: const Text('重试')),
                ],
              ),
            ),
          ),
        )
      : LoginPage(initialMessage: message);
}

Future<void> _discardRiderSession(String token) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString('rider_token') != token) return;
  await prefs.remove('rider_token');
  await prefs.setBool('rider_online_desired', false);
}

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.configuration = legalConfiguration,
    this.initialMessage = '',
  });
  final LegalConfiguration configuration;
  final String initialMessage;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final phone = TextEditingController(), code = TextEditingController();
  final password = TextEditingController();
  bool consent = false, loading = false, sending = false;
  bool passwordMode = true, obscurePassword = true;
  String message = '';

  @override
  void initState() {
    super.initState();
    message = widget.initialMessage;
  }

  Future<void> send() async {
    if (sending) return;
    if (!consent) {
      if (mounted) setState(() => message = '请先阅读并同意正式协议和隐私政策');
      return;
    }
    if (phone.text.length != 11) {
      setState(() => message = '请输入正确的手机号');
      return;
    }
    setState(() => sending = true);
    try {
      if (!await PrivacyConsent.isCurrent(widget.configuration)) {
        if (mounted) setState(() => message = '请先阅读并同意正式协议和隐私政策');
        return;
      }
      await Api.call(
        '/api/auth/send-code',
        method: 'POST',
        body: {'phone': phone.text},
      );
      if (mounted) setState(() => message = '验证码已发送');
    } catch (e) {
      if (mounted) {
        setState(() => message = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> login() async {
    if (loading || !consent || code.text.isEmpty) return;
    if (!mounted) return;
    setState(() => loading = true);
    try {
      if (!await PrivacyConsent.isCurrent(widget.configuration)) {
        if (mounted) setState(() => message = '请先阅读并同意正式协议和隐私政策');
        return;
      }
      final d = await Api.call(
        '/api/auth/login',
        method: 'POST',
        body: {'phone': phone.text, 'code': code.text},
      );
      await _completeLogin(d);
    } catch (e) {
      if (mounted) {
        setState(() => message = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loginWithPassword() async {
    if (loading || !consent) return;
    if (!RegExp(r'^1\d{10}$').hasMatch(phone.text.trim())) {
      setState(() => message = '请输入正确的手机号');
      return;
    }
    if (password.text.isEmpty) {
      setState(() => message = '请输入密码');
      return;
    }
    if (!mounted) return;
    setState(() {
      loading = true;
      message = '';
    });
    try {
      if (!await PrivacyConsent.isCurrent(widget.configuration)) {
        if (mounted) setState(() => message = '请先阅读并同意正式协议和隐私政策');
        return;
      }
      final d = await Api.call(
        '/api/auth/login-password',
        method: 'POST',
        body: {'phone': phone.text.trim(), 'password': password.text},
      );
      await _completeLogin(d);
    } catch (e) {
      if (mounted) {
        setState(() => message = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> activatePassword() async {
    if (loading || !consent) return;
    if (!RegExp(r'^1\d{10}$').hasMatch(phone.text.trim())) {
      setState(() => message = '请输入正确的手机号');
      return;
    }
    if (!await PrivacyConsent.isCurrent(widget.configuration)) {
      if (mounted) setState(() => message = '请先阅读并同意正式协议和隐私政策');
      return;
    }
    if (!mounted) return;
    final passwordValue = await showDialog<String>(
      context: context,
      builder: (_) => _RiderActivationDialog(
        onSubmit: (token, newPassword) async {
          await Api.call(
            '/api/auth/activate-password',
            method: 'POST',
            body: {'activationToken': token, 'password': newPassword},
          );
        },
      ),
    );
    if (passwordValue == null || !mounted) return;
    password.text = passwordValue;
    await loginWithPassword();
    password.clear();
  }

  Future<void> _completeLogin(Map<String, dynamic> data) async {
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('登录响应缺少有效令牌，请重试');
    }
    final p = await SharedPreferences.getInstance();
    await p.setString('rider_token', token);
    try {
      final profile = await Api.call('/api/user/me');
      if (profile['role'] != 'rider') {
        throw const ApiException('该手机号尚未开通骑手权限，请联系运营人员', code: 403);
      }
      if (data['hasPassword'] == false && !await _setInitialPassword()) {
        await _discardRiderSession(token);
        return;
      }
    } catch (_) {
      await _discardRiderSession(token);
      rethrow;
    }
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Dashboard()),
      );
    }
  }

  Future<bool> _setInitialPassword() async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _InitialPasswordDialog(
            onSubmit: (value) async {
              await Api.call(
                '/api/auth/set-password',
                method: 'POST',
                body: {'password': value},
              );
            },
          ),
        ) ==
        true;
  }

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/rider-login-background.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x12071c3a),
                  Color(0x08071c3a),
                  Color(0x26071c3a),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 700;
                final topSpace =
                    (constraints.maxHeight * (compact ? 0.04 : 0.09)).clamp(
                      16.0,
                      88.0,
                    );
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 18,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        SizedBox(height: topSpace),
                        Image.asset(
                          'assets/images/rider-login-brand.png',
                          width: compact ? 214 : 244,
                          semanticLabel: '快兔配送',
                        ),
                        SizedBox(height: compact ? 20 : 30),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: SizedBox(
                            width: double.infinity,
                            child: _FrostedLoginPanel(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _LoginInput(
                                    controller: phone,
                                    icon: Icons.person_outline,
                                    hint: '手机号',
                                    keyboardType: TextInputType.phone,
                                    maxLength: 11,
                                  ),
                                  const SizedBox(height: 8),
                                  if (passwordMode)
                                    _LoginInput(
                                      controller: password,
                                      icon: Icons.lock_outline,
                                      hint: '密码',
                                      obscureText: obscurePassword,
                                      trailing: IconButton(
                                        tooltip: obscurePassword
                                            ? '显示密码'
                                            : '隐藏密码',
                                        onPressed: () => setState(
                                          () => obscurePassword =
                                              !obscurePassword,
                                        ),
                                        icon: Icon(
                                          obscurePassword
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                          color: const Color(0xff586879),
                                        ),
                                      ),
                                    )
                                  else
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _LoginInput(
                                            controller: code,
                                            icon: Icons.lock_outline,
                                            hint: '短信验证码',
                                            keyboardType: TextInputType.number,
                                            maxLength: 6,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        TextButton(
                                          onPressed: sending ? null : send,
                                          child: Text(
                                            sending ? '发送中' : '获取验证码',
                                          ),
                                        ),
                                      ],
                                    ),
                                  SizedBox(height: compact ? 14 : 20),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 52,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xffffa127),
                                            Color(0xfff0440a),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(32),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x40ec5b18),
                                            blurRadius: 16,
                                            offset: Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.transparent,
                                          disabledBackgroundColor:
                                              Colors.transparent,
                                          shadowColor: Colors.transparent,
                                          shape: const StadiumBorder(),
                                        ),
                                        onPressed: loading || !consent
                                            ? null
                                            : passwordMode
                                            ? loginWithPassword
                                            : login,
                                        child: Text(
                                          loading ? '登录中…' : '登录',
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (message.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        message,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xff9b2417),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: loading
                              ? null
                              : () => setState(() {
                                  passwordMode = !passwordMode;
                                  message = '';
                                }),
                          child: Text(
                            passwordMode ? '使用短信验证码登录' : '使用密码登录',
                            style: const TextStyle(
                              color: Color(0xff233c57),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: loading || !consent
                              ? null
                              : activatePassword,
                          child: const Text(
                            '使用管理员激活码设置密码',
                            style: TextStyle(color: Color(0xff233c57)),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: Column(
                            children: [
                              CheckboxListTile(
                                value: consent,
                                onChanged: (v) =>
                                    setState(() => consent = v ?? false),
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                activeColor: const Color(0xfff05b1b),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                title: const Text(
                                  '我已阅读并同意用户服务协议和隐私政策',
                                  style: TextStyle(
                                    color: Color(0xff233c57),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              TextButtonTheme(
                                data: TextButtonThemeData(
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xff233c57),
                                  ),
                                ),
                                child: LegalLinks(
                                  configuration: widget.configuration,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _FrostedLoginPanel extends StatelessWidget {
  const _FrostedLoginPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x80ffffff), Color(0x24ffffff), Color(0x60ffffff)],
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0xdfffffff), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2b193c63),
              blurRadius: 30,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: child,
      ),
    ),
  );
}

class _InitialPasswordDialog extends StatefulWidget {
  const _InitialPasswordDialog({required this.onSubmit});

  final Future<void> Function(String password) onSubmit;

  @override
  State<_InitialPasswordDialog> createState() => _InitialPasswordDialogState();
}

class _InitialPasswordDialogState extends State<_InitialPasswordDialog> {
  final first = TextEditingController();
  final confirm = TextEditingController();
  bool submitting = false;
  String error = '';

  Future<void> submit() async {
    final value = first.text;
    if (value.length < 6 || value.length > 20) {
      setState(() => error = '密码长度需为 6–20 位');
      return;
    }
    if (value != confirm.text) {
      setState(() => error = '两次输入的密码不一致');
      return;
    }
    setState(() {
      submitting = true;
      error = '';
    });
    try {
      await widget.onSubmit(value);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          submitting = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      first.clear();
      confirm.clear();
    }
  }

  @override
  void dispose() {
    first.clear();
    confirm.clear();
    first.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('设置登录密码'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('请为此骑手账号设置 6–20 位密码。密码仅提交给账号服务，不会保存在本机。'),
        const SizedBox(height: 16),
        TextField(
          controller: first,
          obscureText: true,
          autofocus: true,
          maxLength: 20,
          decoration: const InputDecoration(labelText: '新密码'),
        ),
        TextField(
          controller: confirm,
          obscureText: true,
          maxLength: 20,
          decoration: const InputDecoration(labelText: '再次输入'),
        ),
        if (error.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: submitting ? null : () => Navigator.of(context).pop(false),
        child: const Text('退出登录'),
      ),
      FilledButton(
        onPressed: submitting ? null : submit,
        child: Text(submitting ? '保存中…' : '设置密码'),
      ),
    ],
  );
}

class _RiderActivationDialog extends StatefulWidget {
  const _RiderActivationDialog({required this.onSubmit});
  final Future<void> Function(String token, String password) onSubmit;

  @override
  State<_RiderActivationDialog> createState() => _RiderActivationDialogState();
}

class _RiderActivationDialogState extends State<_RiderActivationDialog> {
  final token = TextEditingController();
  final first = TextEditingController();
  final confirm = TextEditingController();
  bool submitting = false;
  String error = '';

  Future<void> submit() async {
    final activationToken = token.text.trim();
    final password = first.text;
    if (activationToken.isEmpty) {
      setState(() => error = '请输入运营人员提供的一次性激活码');
      return;
    }
    if (password.length < 6 || password.length > 20) {
      setState(() => error = '密码长度需为 6–20 位');
      return;
    }
    if (password != confirm.text) {
      setState(() => error = '两次输入的密码不一致');
      return;
    }
    setState(() {
      submitting = true;
      error = '';
    });
    try {
      await widget.onSubmit(activationToken, password);
      if (mounted) Navigator.of(context).pop(password);
    } catch (e) {
      if (mounted) {
        setState(() {
          submitting = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      token.clear();
      first.clear();
      confirm.clear();
    }
  }

  @override
  void dispose() {
    token.clear();
    first.clear();
    confirm.clear();
    token.dispose();
    first.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('骑手首次激活'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('输入运营人员提供的 15 分钟一次性激活码，并由本人设置新密码。'),
        const SizedBox(height: 12),
        TextField(
          controller: token,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(labelText: '一次性激活码'),
        ),
        TextField(
          controller: first,
          obscureText: true,
          maxLength: 20,
          decoration: const InputDecoration(labelText: '新密码'),
        ),
        TextField(
          controller: confirm,
          obscureText: true,
          maxLength: 20,
          decoration: const InputDecoration(labelText: '再次输入密码'),
        ),
        if (error.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: submitting ? null : () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: submitting ? null : submit,
        child: Text(submitting ? '设置中…' : '设置密码'),
      ),
    ],
  );
}

class _LoginInput extends StatelessWidget {
  const _LoginInput({
    required this.controller,
    required this.icon,
    required this.hint,
    this.keyboardType,
    this.maxLength,
    this.obscureText = false,
    this.trailing,
  });

  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final TextInputType? keyboardType;
  final int? maxLength;
  final bool obscureText;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0x99ffffff))),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 44,
          child: Icon(icon, size: 25, color: const Color(0xff536174)),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            maxLength: maxLength,
            obscureText: obscureText,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(color: Color(0xff1e2b3c), fontSize: 16),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                color: Color(0xff788596),
                fontSize: 16,
              ),
              counterText: '',
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  List<Map<String, dynamic>> orders = [];
  bool loading = true;
  String error = '';
  int pageIndex = 0;
  bool isOnline = false;
  bool backgroundStandby = false;
  bool presenceLoading = true;
  bool locationStarting = false;
  bool _changingPresence = false;
  String presenceMessage = '';
  StreamSubscription<Position>? _positionSubscription;
  Position? _pendingPosition;
  String? _pendingPositionTraceId;
  bool _uploadingLocation = false;
  Timer? _locationWatchdog;
  Timer? _heartbeatTimer;
  Timer? _heartbeatRetryTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _heartbeatInFlight = false;
  DateTime? _lastLocationCallbackAt;
  StreamSubscription<dynamic>? _nativePositionSubscription;
  StreamSubscription<dynamic>? _orderNotificationClickSubscription;
  WebSocket? _iosOrderSocket;
  Timer? _iosOrderReconnectTimer;
  bool _iosOrderSocketDesired = false;
  bool _iosOrderSocketConnecting = false;
  int _iosOrderReconnectAttempt = 0;
  final Set<String> _iosSeenDispatches = <String>{};
  int _ordersLoadGeneration = 0;
  Timer? _inviteTicker;
  final Set<String> _expiredInvites = {};
  static const _permissionChannel = MethodChannel('kuaintu_rider/permissions');
  static const _nativeLocationChannel = EventChannel(
    'kuaintu_rider/native_location',
  );
  static const _orderNotificationClickChannel = EventChannel(
    'kuaintu_rider/order_notification_click',
  );
  static const _apnsNotificationChannel = EventChannel(
    'kuaintu_rider/apns_notification',
  );
  StreamSubscription<dynamic>? _apnsNotificationSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    RiderLocationDiagnostics.record('app.dashboard.created');
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      (results) {
        if (results.any((result) => result != ConnectivityResult.none) &&
            isOnline) {
          _heartbeatRetryTimer?.cancel();
          _heartbeatRetryTimer = null;
          _ensureHeartbeatTimer();
          unawaited(_sendHeartbeat());
          // A WebSocket can remain half-open while the device is offline and
          // therefore never emit onDone.  Explicitly kick the iOS connection
          // state machine on network recovery so an online rider does not
          // need to leave and re-enter the dashboard to receive orders.
          if (Platform.isIOS) _startIosOrderSocket();
        }
      },
      onError: (_) {
        // Connectivity notifications are advisory. Keep the normal foreground
        // timer alive and retry shortly if the stream itself reports an error.
        if (isOnline) _scheduleHeartbeatRetry();
      },
    );
    _inviteTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      if (_expiredInvites.length > 200) _expiredInvites.clear();
      bool expired = false;
      for (final o in orders) {
        final dispatch = o['dispatchId']?.toString();
        final deadline = (o['expiresAtMillis'] as num?)?.toInt();
        if (dispatch != null &&
            deadline != null &&
            deadline <= DateTime.now().millisecondsSinceEpoch &&
            _expiredInvites.add(dispatch)) {
          expired = true;
        }
      }
      if (expired) {
        unawaited(load(silent: true));
      } else if (orders.any((o) => o['dispatchId'] != null)) {
        setState(() {});
      }
    });
    _listenForOrderNotificationClicks();
    if (Platform.isIOS) {
      _listenForApnsNotifications();
      _permissionChannel.setMethodCallHandler(_handlePermissionChannelCall);
    }
    load();
    _loadPresence();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RiderLocationDiagnostics.record(
      'app.dashboard.disposed',
      details: {'hadLocationSubscription': _positionSubscription != null},
    );
    _inviteTicker?.cancel();
    _stopHeartbeat();
    _heartbeatRetryTimer?.cancel();
    _heartbeatRetryTimer = null;
    unawaited(_connectivitySubscription?.cancel());
    _connectivitySubscription = null;
    _locationWatchdog?.cancel();
    _stopIosOrderSocket();
    unawaited(_positionSubscription?.cancel());
    unawaited(_orderNotificationClickSubscription?.cancel());
    unawaited(_apnsNotificationSubscription?.cancel());
    _positionSubscription = null;
    super.dispose();
  }

  void _listenForOrderNotificationClicks() {
    if (!Platform.isAndroid) return;
    _orderNotificationClickSubscription = _orderNotificationClickChannel
        .receiveBroadcastStream()
        .listen(
          (event) {
            try {
              final decoded = jsonDecode(event.toString());
              if (decoded is Map<String, dynamic>) {
                if (decoded['_notificationAction'] == 'received') {
                  RiderLocationDiagnostics.record(
                    'order.list.notification_received',
                    details: {'orderId': decoded['orderId']},
                  );
                  if (WidgetsBinding.instance.lifecycleState ==
                      AppLifecycleState.resumed) {
                    unawaited(load(silent: true));
                  }
                } else {
                  unawaited(_openDispatchNotification(decoded));
                }
              }
            } catch (error) {
              RiderLocationDiagnostics.record(
                'order.notification.open_parse_failed',
                details: {'reason': error.toString()},
              );
            }
          },
          onError: (Object error) {
            RiderLocationDiagnostics.record(
              'order.notification.click_stream_error',
              details: {'reason': error.toString()},
            );
          },
        );
  }

  // APNs notification tap → open dispatch dialog (iOS only)
  void _listenForApnsNotifications() {
    _apnsNotificationSubscription = _apnsNotificationChannel
        .receiveBroadcastStream()
        .listen(
          (event) {
            try {
              final Map<String, dynamic> decoded = Map<String, dynamic>.from(
                event as Map,
              );
              RiderLocationDiagnostics.record(
                'order.apns.received',
                details: {'dispatchId': decoded['dispatchId']},
              );
              unawaited(_openDispatchNotification(decoded));
            } catch (error) {
              RiderLocationDiagnostics.record(
                'order.apns.parse_failed',
                details: {'reason': error.toString()},
              );
            }
          },
          onError: (Object error) {
            RiderLocationDiagnostics.record(
              'order.apns.stream_error',
              details: {'reason': error.toString()},
            );
          },
        );
  }

  // Called by iOS native side via MethodChannel for APNs device token events.
  Future<dynamic> _handlePermissionChannelCall(MethodCall call) async {
    if (call.method == 'apnsDeviceToken') {
      final token = call.arguments?.toString() ?? '';
      if (token.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('apns_device_token', token);
      RiderLocationDiagnostics.record(
        'apns.token.received',
        details: {'token': '${token.substring(0, 8)}...'},
      );
      // The native callback can arrive before login. Keep the token, then
      // retry after authentication instead of treating the first 401 as a
      // permanent registration result.
      unawaited(_registerDeviceToken(token: token));
    } else if (call.method == 'apnsDeviceTokenFailed') {
      RiderLocationDiagnostics.record(
        'apns.token.failed',
        details: {'reason': call.arguments?.toString()},
      );
    }
    return null;
  }

  Future<void> _openDispatchNotification(Map<String, dynamic> event) async {
    final dispatchId = event['dispatchId']?.toString() ?? '';
    final orderId = event['orderId']?.toString() ?? '';
    if (dispatchId.isEmpty || orderId.isEmpty) return;
    // A tapped APNs notification resumes the app from lock-screen standby.
    // Clear standby before the viewed/accept path so the normal heartbeat and
    // acceptance checks see a foreground rider.
    if (Platform.isIOS && backgroundStandby) {
      await _clearBackgroundStandby();
      _ensureHeartbeatTimer();
      await _sendHeartbeat();
    }
    if (mounted) setState(() => pageIndex = 0);
    try {
      await Api.call(
        '/api/rider/dispatches/$dispatchId/viewed',
        method: 'POST',
      );
    } catch (error) {
      RiderLocationDiagnostics.record(
        'order.notification.viewed_ack_failed',
        details: {'dispatchId': dispatchId, 'reason': error.toString()},
      );
    }
    await load();
    if (!mounted) return;
    final order = orders.cast<Map<String, dynamic>?>().firstWhere(
      (item) => item?['orderId']?.toString() == orderId,
      orElse: () => null,
    );
    final detail = order ?? event;
    final eventExpiresAt = (event['expiresAtMillis'] as num?)?.toInt();
    final eventStillActive =
        eventExpiresAt == null ||
        eventExpiresAt > DateTime.now().millisecondsSinceEpoch;
    final canAccept = order == null
        ? eventStillActive
        : order['deliveryStatus'] == 'awaiting_assignment' &&
              order['dispatchId']?.toString() == dispatchId;
    if (order == null) {
      RiderLocationDiagnostics.record(
        'order.notification.order_list_miss_fallback',
        details: {'dispatchId': dispatchId},
      );
    }
    await showDialog<void>(
      context: context,
      builder: (_) => DispatchInvitationDialog(
        orderId: orderId,
        address: detail['deliveryAddress']?.toString() ?? '暂无送达地址',
        canAccept: canAccept,
        expiresAtMillis: (detail['expiresAtMillis'] as num?)?.toInt(),
        storeName: detail['storeName']?.toString(),
        deliverySlotStart: detail['deliverySlotStart']?.toString(),
        deliverySlotEnd: detail['deliverySlotEnd']?.toString(),
        onAccept: () => action(orderId, 'accept', dispatchId: dispatchId),
        onReject: () => rejectDispatch(dispatchId),
      ),
    );
  }

  Future<bool> rejectDispatch(String dispatchId) async {
    try {
      await Api.call(
        '/api/rider/dispatches/$dispatchId/reject',
        method: 'POST',
      );
      await load();
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
      await load(silent: true);
      return false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    RiderLocationDiagnostics.record(
      'app.lifecycle',
      details: {'state': state.name, 'isOnline': isOnline},
    );
    final riderIntendsOnline = isOnline || backgroundStandby;
    if (state == AppLifecycleState.resumed) {
      // Restore from background-standby: clear the server-side flag and
      // reconnect WebSocket so live dispatch notifications resume over WS.
      unawaited(_retryPendingOffline());
      unawaited(load(silent: true));
      if (riderIntendsOnline) {
        unawaited(_registerDeviceToken());
        unawaited(_resumePresenceAfterLifecycle());
        unawaited(_refreshCurrentLocation());
      }
      if (Platform.isIOS && riderIntendsOnline) _startIosOrderSocket();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // App going to background: stop WS (iOS suspends TCP anyway) and mark
      // background-standby on the server so the admin view shows the correct
      // state instead of "offline".  Heartbeat timer is left running; on iOS
      // it only fires when resumed, so it does not consume background time.
      if (Platform.isIOS && isOnline) {
        _stopIosOrderSocket();
        unawaited(_setBackgroundStandby());
      }
    }
  }

  Future<void> _setBackgroundStandby() async {
    try {
      await Api.call('/api/rider/background-standby', method: 'POST');
      if (mounted) {
        setState(() {
          isOnline = false;
          backgroundStandby = true;
          presenceMessage = '锁屏待唤醒，解锁后恢复接单';
        });
      }
      RiderLocationDiagnostics.record('rider.background_standby.set');
    } catch (error) {
      RiderLocationDiagnostics.record(
        'rider.background_standby.set_failed',
        details: {'reason': error.toString()},
      );
    }
  }

  Future<void> _clearBackgroundStandby() async {
    try {
      final status = await Api.call(
        '/api/rider/background-standby/clear',
        method: 'POST',
      );
      if (mounted) {
        setState(() {
          isOnline = status['isOnline'] == true;
          backgroundStandby = status['backgroundStandby'] == true;
          presenceMessage = '';
        });
      }
      RiderLocationDiagnostics.record('rider.background_standby.cleared');
    } catch (error) {
      RiderLocationDiagnostics.record(
        'rider.background_standby.clear_failed',
        details: {'reason': error.toString()},
      );
    }
  }

  Future<void> _resumePresenceAfterLifecycle() async {
    if (Platform.isIOS && backgroundStandby) {
      await _clearBackgroundStandby();
    }
    if (isOnline) {
      _ensureHeartbeatTimer();
      await _sendHeartbeat();
    }
  }

  Future<void> _refreshCurrentLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!isOnline || position.isMocked) return;
      _queueLocation(position);
    } catch (error) {
      RiderLocationDiagnostics.record(
        'location.foreground_refresh.failed',
        details: {'reason': error.toString()},
      );
    }
  }

  Future<void> _loadPresence() async {
    try {
      final status = await Api.call('/api/rider/presence');
      final online = status['isOnline'] == true;
      final backgroundStandby = status['backgroundStandby'] == true;
      RiderLocationDiagnostics.record(
        'presence.loaded',
        details: {'isOnline': online, 'backgroundStandby': backgroundStandby},
      );
      if (mounted) {
        setState(() {
          isOnline = online;
          this.backgroundStandby = backgroundStandby;
          if (backgroundStandby && !online) {
            presenceMessage = '锁屏待唤醒，解锁后恢复接单';
          }
        });
      }
      final prefs = await SharedPreferences.getInstance();
      if (Platform.isIOS) unawaited(_registerDeviceToken());
      if (prefs.getBool('rider_offline_pending') == true) {
        await _goOffline();
        return;
      }
      if (backgroundStandby &&
          prefs.getBool('rider_online_desired') == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await _clearBackgroundStandby();
        _ensureHeartbeatTimer();
        unawaited(_sendHeartbeat());
      }
      if ((online || backgroundStandby) &&
          prefs.getBool('rider_online_desired') == true) {
        _ensureHeartbeatTimer();
        if (!await PrivacyConsent.isCurrent(legalConfiguration) ||
            prefs.getString('rider_location_consent') !=
                legalConfiguration.consentIdentity) {
          await _goOffline();
          return;
        }
        RiderLocationDiagnostics.record('location.restore_requested');
        await _startLocationStream(requestPermissions: false);
      }
    } catch (_) {
      if (mounted) setState(() => presenceMessage = '无法同步骑手状态，请检查网络');
    } finally {
      if (mounted) setState(() => presenceLoading = false);
    }
  }

  Future<void> _retryPendingOffline() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('rider_offline_pending') != true) return;
    try {
      await Api.call('/api/rider/offline', method: 'POST');
      await prefs.remove('rider_offline_pending');
    } catch (_) {
      // Retry only on resume; do not keep a background polling loop alive.
    }
  }

  Future<void> _toggleOnline(bool value) async {
    if (_changingPresence) return;
    _changingPresence = true;
    try {
      await _changeOnline(value);
    } finally {
      _changingPresence = false;
    }
  }

  Future<void> _changeOnline(bool value) async {
    if (locationStarting || presenceLoading) return;
    final traceId = RiderLocationDiagnostics.newTraceId();
    RiderLocationDiagnostics.record(
      value ? 'rider.online.requested' : 'rider.offline.requested',
      traceId: traceId,
    );
    if (!value) {
      await _goOffline();
      return;
    }
    if (!await PrivacyConsent.isCurrent(legalConfiguration)) {
      if (mounted) setState(() => presenceMessage = '请先阅读并同意当前隐私政策');
      return;
    }
    final authorization = await SharedPreferences.getInstance();
    if (authorization.getString('rider_location_consent') !=
        legalConfiguration.consentIdentity) {
      if (!mounted) return;
      final approved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('上线期间持续定位说明'),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '上线后，即使锁屏或切换到其他应用，也会约每15秒请求 GPS/网络位置，并向当前配置的服务上传位置、精度和采集时间，用于派单及配送进度。下线后停止定位。系统权限由你自主决定，可在系统设置中撤销。',
                ),
                LegalLinks(),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('暂不上线'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('同意并申请权限'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      await authorization.setString(
        'rider_location_consent',
        legalConfiguration.consentIdentity,
      );
    }
    if (!mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    setState(() {
      locationStarting = true;
      presenceMessage = '';
    });
    try {
      if (!await _ensureLocationAuthorization()) {
        throw Exception(
          Platform.isIOS ? '请在系统设置中将位置权限设为“始终”，并开启精确位置后再上线' : '需要授予精确定位权限后才能上线',
        );
      }
      RiderLocationDiagnostics.record(
        'permission.location.granted',
        traceId: traceId,
        details: {'accuracy': 'precise'},
      );
      if (Platform.isAndroid) {
        final allowed =
            await _permissionChannel.invokeMethod<bool>(
              'requestNotificationPermission',
            ) ??
            false;
        if (!allowed && mounted) {
          setState(() => presenceMessage = '未开启通知权限，锁屏订单提醒可能无法显示；可在系统设置中开启');
        }
        RiderLocationDiagnostics.record(
          'permission.notification.result',
          traceId: traceId,
          details: {'granted': allowed},
        );
      } else if (Platform.isIOS) {
        final allowed =
            await _permissionChannel.invokeMethod<bool>(
              'requestNotificationPermission',
            ) ??
            false;
        if (!allowed && mounted) {
          setState(() => presenceMessage = '未开启通知权限，锁屏订单提醒可能无法显示；可在系统设置中开启');
        }
        RiderLocationDiagnostics.record(
          'permission.notification.result',
          traceId: traceId,
          details: {'granted': allowed},
        );
      }
      final locationDiagnostics = await _diagnoseLocation(traceId);
      await Api.call('/api/rider/online', method: 'POST');
      RiderLocationDiagnostics.record(
        'rider.online.confirmed',
        traceId: traceId,
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rider_online_desired', true);
      await prefs.remove('rider_offline_pending');
      // Register APNs device token now that the rider is online and consented.
      if (Platform.isIOS) unawaited(_registerDeviceToken());
      if (mounted) {
        setState(() {
          isOnline = true;
          backgroundStandby = false;
          if (testLocationMode) {
            presenceMessage = '测试模式：只上报固定模拟坐标';
          }
        });
      }
      _ensureHeartbeatTimer();
      unawaited(_sendHeartbeat());
      await _startLocationStream(
        requestPermissions: false,
        traceId: traceId,
        nativeDiagnostics: locationDiagnostics,
      );
      if (Platform.isIOS) _startIosOrderSocket();
    } catch (e) {
      RiderLocationDiagnostics.record(
        'rider.online.failure',
        traceId: traceId,
        details: {'reason': e.toString()},
      );
      if (Platform.isAndroid) {
        await _nativePositionSubscription?.cancel();
        _nativePositionSubscription = null;
        try {
          await _permissionChannel.invokeMethod<void>(
            'stopNativeLocationService',
          );
        } catch (_) {}
      }
      try {
        await Api.call('/api/rider/offline', method: 'POST');
      } catch (_) {}
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rider_online_desired', false);
      if (mounted) {
        setState(() {
          isOnline = false;
          presenceMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => locationStarting = false);
    }
  }

  void _ensureHeartbeatTimer() {
    if (!isOnline || _heartbeatTimer != null) return;
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_sendHeartbeat());
      }
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _heartbeatRetryTimer?.cancel();
    _heartbeatRetryTimer = null;
  }

  void _scheduleHeartbeatRetry() {
    if (!mounted ||
        !isOnline ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        _heartbeatRetryTimer != null) {
      return;
    }
    _heartbeatRetryTimer = Timer(const Duration(seconds: 5), () {
      _heartbeatRetryTimer = null;
      if (isOnline &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_sendHeartbeat());
      }
    });
  }

  Future<void> _sendHeartbeat() async {
    if (!mounted ||
        !isOnline ||
        _heartbeatInFlight ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _heartbeatInFlight = true;
    try {
      await Api.call('/api/rider/heartbeat', method: 'POST');
      _heartbeatRetryTimer?.cancel();
      _heartbeatRetryTimer = null;
      RiderLocationDiagnostics.record('rider.heartbeat.sent');
    } catch (error) {
      RiderLocationDiagnostics.record(
        'rider.heartbeat.failed',
        details: {'reason': error.toString()},
      );
      if (error is ApiException && error.isAuthenticationFailure && mounted) {
        _stopHeartbeat();
        setState(() {
          isOnline = false;
          presenceMessage = '在线状态已失效，请重新登录后上线';
        });
      } else {
        // Keep the rider locally online through transient network failures;
        // retry while the app is foregrounded instead of waiting for a
        // restart or the next 30-second tick.
        _scheduleHeartbeatRetry();
      }
    } finally {
      _heartbeatInFlight = false;
    }
  }

  Future<void> _registerDeviceToken({String? token}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('rider_token');
      if (authToken == null || authToken.isEmpty) {
        RiderLocationDiagnostics.record('apns.token.deferred_until_login');
        return;
      }
      final resolvedToken =
          token ??
          await _permissionChannel.invokeMethod<String>('getDeviceToken') ??
          prefs.getString('apns_device_token');
      if (resolvedToken == null || resolvedToken.isEmpty) {
        RiderLocationDiagnostics.record('apns.token.unavailable');
        return;
      }
      await Api.call(
        '/api/rider/device-token',
        method: 'POST',
        body: {
          'platform': 'ios',
          'deviceToken': resolvedToken,
          'bundleId': 'com.kuaintu.kuaintuRider',
          'sandbox': apnsSandbox,
        },
      );
      RiderLocationDiagnostics.record(
        'apns.token.registered',
        details: {'sandbox': apnsSandbox},
      );
    } catch (error) {
      RiderLocationDiagnostics.record(
        'apns.token.register_failed',
        details: {'reason': error.toString()},
      );
    }
  }

  Future<bool> _ensureLocationAuthorization() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (Platform.isIOS && permission == LocationPermission.whileInUse) {
      try {
        await _permissionChannel.invokeMethod<bool>(
          'requestAlwaysLocationPermission',
        );
        permission = await Geolocator.checkPermission();
      } catch (error) {
        RiderLocationDiagnostics.record(
          'permission.location.always_request_failed',
          details: {'reason': error.toString()},
        );
      }
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return false;
    }
    // iOS background updates require the user to choose "Always".  The
    // system controls this upgrade; we only explain the required setting and
    // never attempt to bypass it.
    if (Platform.isIOS && permission != LocationPermission.always) {
      return false;
    }
    return await Geolocator.getLocationAccuracy() ==
        LocationAccuracyStatus.precise;
  }

  void _startIosOrderSocket() {
    if (!Platform.isIOS) return;
    _iosOrderSocketDesired = true;
    _iosOrderReconnectTimer?.cancel();
    _iosOrderReconnectTimer = null;
    unawaited(_connectIosOrderSocket());
  }

  void _stopIosOrderSocket() {
    _iosOrderSocketDesired = false;
    _iosOrderReconnectTimer?.cancel();
    _iosOrderReconnectTimer = null;
    _iosOrderReconnectAttempt = 0;
    final socket = _iosOrderSocket;
    _iosOrderSocket = null;
    _iosOrderSocketConnecting = false;
    if (socket != null) unawaited(socket.close());
  }

  Future<void> _connectIosOrderSocket() async {
    if (!Platform.isIOS ||
        !_iosOrderSocketDesired ||
        _iosOrderSocket != null ||
        _iosOrderSocketConnecting) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('rider_token');
    if (token == null || token.isEmpty) {
      _scheduleIosOrderReconnect();
      return;
    }
    final wsUrl =
        '${apiBase.replaceFirst(RegExp(r'/+$'), '').replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://')}/ws/rider-orders';
    _iosOrderSocketConnecting = true;
    RiderLocationDiagnostics.record(
      'order.socket.connecting',
      details: {'platform': 'iOS'},
    );
    try {
      final socket = await WebSocket.connect(wsUrl);
      if (!_iosOrderSocketDesired) {
        await socket.close();
        return;
      }
      _iosOrderSocket = socket;
      _iosOrderReconnectAttempt = 0;
      socket.add(jsonEncode({'type': 'authenticate', 'token': token}));
      RiderLocationDiagnostics.record('order.socket.open');
      socket.listen(
        _handleIosOrderSocketMessage,
        onError: (Object error, StackTrace stack) {
          RiderLocationDiagnostics.record(
            'order.socket.failure',
            details: {'reason': error.toString()},
          );
          _iosOrderSocket = null;
          _scheduleIosOrderReconnect();
        },
        onDone: () {
          RiderLocationDiagnostics.record(
            'order.socket.closed',
            details: {'code': socket.closeCode},
          );
          if (identical(_iosOrderSocket, socket)) _iosOrderSocket = null;
          _scheduleIosOrderReconnect();
        },
        cancelOnError: false,
      );
    } catch (error) {
      RiderLocationDiagnostics.record(
        'order.socket.connect_failed',
        details: {'reason': error.toString()},
      );
      _scheduleIosOrderReconnect();
    } finally {
      _iosOrderSocketConnecting = false;
    }
  }

  void _scheduleIosOrderReconnect() {
    if (!Platform.isIOS ||
        !_iosOrderSocketDesired ||
        _iosOrderReconnectTimer != null) {
      return;
    }
    _iosOrderReconnectAttempt++;
    final exponent = _iosOrderReconnectAttempt.clamp(1, 4).toInt();
    final delaySeconds = (2 << (exponent - 1)).clamp(2, 30).toInt();
    _iosOrderReconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      _iosOrderReconnectTimer = null;
      unawaited(_connectIosOrderSocket());
    });
    RiderLocationDiagnostics.record(
      'order.socket.reconnect_scheduled',
      details: {
        'attempt': _iosOrderReconnectAttempt,
        'delaySeconds': delaySeconds,
      },
    );
  }

  void _handleIosOrderSocketMessage(dynamic raw) {
    if (raw is! String) return;
    dynamic message;
    try {
      message = jsonDecode(raw);
    } catch (error) {
      RiderLocationDiagnostics.record(
        'order.socket.message_parse_failed',
        details: {'reason': error.toString()},
      );
      return;
    }
    if (message is! Map) return;
    final type = message['type']?.toString();
    if (type == 'authenticated') {
      RiderLocationDiagnostics.record('order.socket.authenticated');
      return;
    }
    final event = (message['event'] as Map?)?.cast<String, dynamic>();
    if (event == null) return;
    if (type == 'new_order') {
      final dispatchId = event['dispatchId']?.toString() ?? '';
      if (dispatchId.isEmpty || !_iosSeenDispatches.add(dispatchId)) return;
      if (_iosSeenDispatches.length > 100) {
        _iosSeenDispatches.remove(_iosSeenDispatches.first);
      }
      RiderLocationDiagnostics.record(
        'order.notification.received',
        details: {'dispatchId': dispatchId},
      );
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_openDispatchNotification(event));
      } else {
        unawaited(_showIosOrderNotification(event));
        unawaited(load(silent: true));
      }
    } else if (type == 'dispatch_closed') {
      final dispatchId = event['dispatchId']?.toString() ?? '';
      if (dispatchId.isNotEmpty) {
        unawaited(
          _permissionChannel.invokeMethod<void>(
            'cancelLocalOrderNotification',
            {'dispatchId': dispatchId},
          ),
        );
      }
      unawaited(load(silent: true));
    }
  }

  Future<void> _showIosOrderNotification(Map<String, dynamic> event) async {
    final dispatchId = event['dispatchId']?.toString() ?? '';
    if (dispatchId.isEmpty) return;
    final expiresAt = (event['expiresAtMillis'] as num?)?.toInt();
    if (expiresAt != null &&
        expiresAt <= DateTime.now().millisecondsSinceEpoch) {
      return;
    }
    try {
      await _permissionChannel.invokeMethod<void>(
        'showLocalOrderNotification',
        {'dispatchId': dispatchId},
      );
      RiderLocationDiagnostics.record(
        'order.notification.shown',
        details: {'dispatchId': dispatchId},
      );
    } catch (error) {
      RiderLocationDiagnostics.record(
        'order.notification.failed',
        details: {'reason': error.toString()},
      );
    }
  }

  Future<Map<String, dynamic>> _diagnoseLocation(String traceId) async {
    if (Platform.isIOS) {
      final enabled = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      final accuracy = await Geolocator.getLocationAccuracy();
      final diagnostics = <String, dynamic>{
        'platform': 'iOS',
        'locationEnabled': enabled,
        'permission': permission.name,
        'locationAccuracy': accuracy.name,
        'backgroundModeDeclared': true,
        'backgroundPermissionGranted': permission == LocationPermission.always,
      };
      RiderLocationDiagnostics.record(
        'location.availability.ios',
        traceId: traceId,
        details: diagnostics,
      );
      if (permission != LocationPermission.always) {
        throw Exception('请在系统设置中将位置权限设为“始终”，并开启精确位置后再上线');
      }
      if (accuracy != LocationAccuracyStatus.precise) {
        throw Exception('请在系统设置中开启精确位置后再上线');
      }
      if (!enabled) throw Exception('请先开启系统定位服务后再上线');
      return diagnostics;
    }
    final native = await _permissionChannel.invokeMapMethod<String, dynamic>(
      'diagnoseLocation',
    );
    if (native == null) throw Exception('无法读取 Android 原生定位状态');

    bool? geolocatorEnabled;
    String? geolocatorError;
    try {
      geolocatorEnabled = await Geolocator.isLocationServiceEnabled();
    } catch (error) {
      geolocatorError = error.toString();
    }
    RiderLocationDiagnostics.record(
      'location.availability.comparison',
      traceId: traceId,
      details: {
        'nativeLocationEnabled': native['locationEnabled'],
        'gpsProviderEnabled': native['gpsProviderEnabled'],
        'networkProviderEnabled': native['networkProviderEnabled'],
        'fineLocationGranted': native['fineLocationGranted'],
        'coarseLocationGranted': native['coarseLocationGranted'],
        'locationServiceTypeDeclared': native['locationServiceTypeDeclared'],
        'locationServicePermissionRequired':
            native['locationServicePermissionRequired'],
        'locationServicePermissionGranted':
            native['locationServicePermissionGranted'],
        'geolocatorEnabled': geolocatorEnabled,
        'geolocatorError': geolocatorError,
        'fusedSettingsSuccess': native['fusedSettingsSuccess'],
        'fusedSettingsException': native['fusedSettingsException'],
        'fusedSettingsStatusCode': native['fusedSettingsStatusCode'],
        'fusedSettingsStatusMessage': native['fusedSettingsStatusMessage'],
      },
    );

    final locationEnabled = native['locationEnabled'] == true;
    final providerEnabled =
        native['gpsProviderEnabled'] == true ||
        native['networkProviderEnabled'] == true;
    final permissionGranted =
        native['fineLocationGranted'] == true ||
        native['coarseLocationGranted'] == true;
    if (native['locationServiceTypeDeclared'] != true ||
        native['locationServicePermissionGranted'] != true) {
      throw Exception('Android 定位前台服务类型或权限声明不完整');
    }
    if (!permissionGranted) throw Exception('尚未授予位置权限');
    if (!locationEnabled || !providerEnabled) {
      throw Exception('Android 系统定位或 GPS/Network Provider 未开启');
    }
    if (geolocatorEnabled != true) {
      RiderLocationDiagnostics.record(
        'location.backend.fallback_selected',
        traceId: traceId,
        details: {
          'backend': 'AndroidLocationManager',
          'reason': 'native location providers are enabled; Fused settings check failed',
        },
      );
    }
    return native;
  }

  Future<void> _startLocationStream({
    required bool requestPermissions,
    String? traceId,
    Map<String, dynamic>? nativeDiagnostics,
  }) async {
    if (!await PrivacyConsent.isCurrent(legalConfiguration)) {
      throw Exception('请先阅读并同意当前隐私政策');
    }
    final authorization = await SharedPreferences.getInstance();
    if (authorization.getString('rider_location_consent') !=
        legalConfiguration.consentIdentity) {
      throw Exception('需要本人确认上线期间的持续定位用途');
    }
    if (_positionSubscription != null || _nativePositionSubscription != null) {
      return;
    }
    final startTraceId = traceId ?? RiderLocationDiagnostics.newTraceId();
    if (requestPermissions && !await _ensureLocationAuthorization()) {
      throw Exception('需要授予精确定位权限后才能上线');
    }
    final diagnostics =
        nativeDiagnostics ?? await _diagnoseLocation(startTraceId);
    final LocationSettings settings = Platform.isIOS
        ? AppleSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 20,
            activityType: ActivityType.otherNavigation,
            pauseLocationUpdatesAutomatically: false,
            showBackgroundLocationIndicator: true,
            allowBackgroundLocationUpdates: true,
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 20,
          );
    RiderLocationDiagnostics.record(
      'location.foreground_service.start_requested',
      traceId: startTraceId,
      details: {
        'platform': Platform.operatingSystem,
        'intervalSeconds': 15,
        'distanceFilterMeters': 20,
        'wakeLock': Platform.isAndroid,
        'testCoordinates': testLocationMode,
        'backend': Platform.isAndroid
            ? 'AndroidLocationManagerService'
            : 'platform',
        'nativeProvidersAvailable': Platform.isIOS
            ? diagnostics['locationEnabled'] == true
            : diagnostics['gpsProviderEnabled'] == true ||
                  diagnostics['networkProviderEnabled'] == true,
      },
    );
    try {
      if (Platform.isAndroid) {
        _nativePositionSubscription = _nativeLocationChannel
            .receiveBroadcastStream()
            .listen(
              (event) {
                try {
                  final data = (event as Map).cast<String, dynamic>();
                  final timestamp = data['timestamp'] as int;
                  final position = Position(
                    latitude: (data['latitude'] as num).toDouble(),
                    longitude: (data['longitude'] as num).toDouble(),
                    timestamp: DateTime.fromMillisecondsSinceEpoch(timestamp),
                    accuracy: (data['accuracy'] as num).toDouble(),
                    altitude: (data['altitude'] as num).toDouble(),
                    altitudeAccuracy: (data['altitudeAccuracy'] as num)
                        .toDouble(),
                    heading: (data['heading'] as num).toDouble(),
                    headingAccuracy: (data['headingAccuracy'] as num)
                        .toDouble(),
                    speed: (data['speed'] as num).toDouble(),
                    speedAccuracy: (data['speedAccuracy'] as num).toDouble(),
                    isMocked: data['isMocked'] == true,
                    hasAccuracy: true,
                    hasAltitude: true,
                    hasHeading: true,
                    hasSpeed: true,
                  );
                  _queueLocation(position);
                } catch (error) {
                  RiderLocationDiagnostics.record(
                    'native.location.event_parse_failed',
                    traceId: startTraceId,
                    details: {'reason': error.toString()},
                  );
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                RiderLocationDiagnostics.record(
                  'native.location.event_stream_error',
                  traceId: startTraceId,
                  details: {'reason': error.toString()},
                );
                if (mounted) {
                  setState(() => presenceMessage = '原生定位暂不可用：$error');
                }
              },
              cancelOnError: false,
            );
        RiderLocationDiagnostics.record(
          'native.location.event_subscription.created',
          traceId: startTraceId,
        );
        final prefs = await SharedPreferences.getInstance();
        await _permissionChannel.invokeMethod<void>(
          'startNativeLocationService',
          {'apiBase': apiBase, 'token': prefs.getString('rider_token')},
        );
      } else {
        _positionSubscription =
            Geolocator.getPositionStream(locationSettings: settings).listen(
              _queueLocation,
              onError: (Object error, StackTrace stackTrace) {
                RiderLocationDiagnostics.record(
                  'location.stream.error',
                  traceId: startTraceId,
                  details: {
                    'code': error is PlatformException ? error.code : null,
                    'reason': error.toString(),
                  },
                );
                if (mounted) setState(() => presenceMessage = '定位暂不可用：$error');
              },
              onDone: () {
                RiderLocationDiagnostics.record(
                  'location.stream.done',
                  traceId: startTraceId,
                );
              },
              cancelOnError: false,
            );
      }
    } catch (error, stackTrace) {
      await _nativePositionSubscription?.cancel();
      _nativePositionSubscription = null;
      RiderLocationDiagnostics.record(
        'location.subscription.create_failed',
        traceId: startTraceId,
        details: {'reason': error.toString(), 'stack': stackTrace.toString()},
      );
      rethrow;
    }
    RiderLocationDiagnostics.record(
      'location.subscription.created',
      traceId: startTraceId,
    );
    _locationWatchdog?.cancel();
    _lastLocationCallbackAt = null;
    _locationWatchdog = Timer.periodic(const Duration(seconds: 30), (_) {
      final last = _lastLocationCallbackAt;
      RiderLocationDiagnostics.record(
        'location.watchdog',
        traceId: startTraceId,
        details: {
          'hasFix': last != null,
          'secondsSinceLastFix': last == null
              ? null
              : DateTime.now().toUtc().difference(last).inSeconds,
        },
      );
    });
    if (Platform.isAndroid) {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final running = await _permissionChannel.invokeMethod<bool>(
          'isNativeLocationServiceRunning',
        );
        RiderLocationDiagnostics.record(
          'location.foreground_service.state',
          traceId: startTraceId,
          details: {'running': running},
        );
        if (Platform.isAndroid && running != true) {
          throw Exception('Android 原生定位前台服务没有成功运行');
        }
      } catch (error) {
        RiderLocationDiagnostics.record(
          'location.foreground_service.state_check_failed',
          traceId: startTraceId,
          details: {'reason': error.toString()},
        );
      }
    }
    if (Platform.isIOS) _startIosOrderSocket();
  }

  void _queueLocation(Position position) {
    final traceId = RiderLocationDiagnostics.newTraceId();
    final capturedAt = position.timestamp.toUtc();
    _lastLocationCallbackAt = DateTime.now().toUtc();
    RiderLocationDiagnostics.record(
      'location.sample',
      traceId: traceId,
      details: {
        'capturedAtUtc': capturedAt.toIso8601String(),
        'callbackAtUtc': _lastLocationCallbackAt!.toIso8601String(),
        'accuracyMeters': position.accuracy,
        'testCoordinates': testLocationMode,
        'isMocked': position.isMocked,
      },
    );
    if (position.isMocked) {
      RiderLocationDiagnostics.record(
        'location.sample.rejected_mocked',
        traceId: traceId,
      );
      return;
    }
    _pendingPosition = position;
    _pendingPositionTraceId = traceId;
    if (!_uploadingLocation) unawaited(_flushLatestLocation());
  }

  Future<void> _flushLatestLocation() async {
    _uploadingLocation = true;
    try {
      while (isOnline && _pendingPosition != null) {
        final position = _pendingPosition!;
        final traceId =
            _pendingPositionTraceId ?? RiderLocationDiagnostics.newTraceId();
        _pendingPosition = null;
        _pendingPositionTraceId = null;
        final body = {
          'eventId': traceId,
          'latitude': testLocationMode ? _testLatitude : position.latitude,
          'longitude': testLocationMode ? _testLongitude : position.longitude,
          'accuracy': testLocationMode ? 5.0 : position.accuracy,
          'speed': testLocationMode || position.speed < 0 ? 0 : position.speed,
          'heading': testLocationMode || position.heading < 0
              ? 0
              : position.heading,
          'capturedAt': position.timestamp.millisecondsSinceEpoch,
        };
        var sent = false;
        for (var attempt = 1; attempt <= 3 && !sent && isOnline; attempt++) {
          try {
            await Api.call(
              '/api/rider/location',
              method: 'POST',
              body: body,
              locationTraceId: traceId,
              locationAttempt: attempt,
            );
            sent = true;
            RiderLocationDiagnostics.record(
              'location.upload.success',
              traceId: traceId,
              details: {
                'capturedAtUtc': position.timestamp.toUtc().toIso8601String(),
                'attempt': attempt,
              },
            );
            if (mounted) {
              final time = DateTime.now().toLocal().toString().substring(
                11,
                19,
              );
              setState(
                () => presenceMessage =
                    '${testLocationMode ? '模拟位置' : '位置'}已同步 $time',
              );
            }
          } catch (error) {
            final prefs = await SharedPreferences.getInstance();
            final stillIntendsOnline =
                isOnline && prefs.getBool('rider_online_desired') == true;
            if (stillIntendsOnline && error.toString().contains('骑手当前未上线')) {
              RiderLocationDiagnostics.record(
                'location.presence.recovery_requested',
                traceId: traceId,
                details: {'attempt': attempt},
              );
              try {
                await Api.call('/api/rider/online', method: 'POST');
                RiderLocationDiagnostics.record(
                  'location.presence.recovered',
                  traceId: traceId,
                  details: {
                    'capturedAtUtc': position.timestamp
                        .toUtc()
                        .toIso8601String(),
                  },
                );
              } catch (recoveryError) {
                RiderLocationDiagnostics.record(
                  'location.presence.recovery_failed',
                  traceId: traceId,
                  details: {'reason': recoveryError.toString()},
                );
              }
            }
            if (attempt < 3) {
              RiderLocationDiagnostics.record(
                'location.upload.retry_scheduled',
                traceId: traceId,
                details: {'attempt': attempt, 'nextAttempt': attempt + 1},
              );
              await Future<void>.delayed(Duration(seconds: 1 << (attempt - 1)));
            }
          }
        }
        if (!sent) {
          RiderLocationDiagnostics.record(
            'location.upload.dropped_after_retries',
            traceId: traceId,
            details: {'attempts': 3},
          );
        }
        // Drop a point after bounded retries; the next fresh fix replaces it.
      }
    } finally {
      _uploadingLocation = false;
      if (isOnline && _pendingPosition != null) {
        unawaited(_flushLatestLocation());
      }
    }
  }

  Future<void> _goOffline() async {
    final traceId = RiderLocationDiagnostics.newTraceId();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rider_online_desired', false);
    _stopHeartbeat();
    RiderLocationDiagnostics.record(
      'rider.offline.stopping_location',
      traceId: traceId,
    );
    _stopIosOrderSocket();
    if (Platform.isAndroid) {
      try {
        await _permissionChannel.invokeMethod<void>(
          'stopNativeLocationService',
        );
      } catch (error) {
        RiderLocationDiagnostics.record(
          'native.location.service_stop_failed',
          traceId: traceId,
          details: {'reason': error.toString()},
        );
      }
    }
    _locationWatchdog?.cancel();
    _locationWatchdog = null;
    await _positionSubscription?.cancel();
    await _nativePositionSubscription?.cancel();
    _nativePositionSubscription = null;
    RiderLocationDiagnostics.record(
      'location.subscription.cancelled',
      traceId: traceId,
    );
    _positionSubscription = null;
    if (Platform.isAndroid) {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final running = await _permissionChannel.invokeMethod<bool>(
          'isNativeLocationServiceRunning',
        );
        RiderLocationDiagnostics.record(
          'location.foreground_service.state_after_stop',
          traceId: traceId,
          details: {'running': running},
        );
      } catch (error) {
        RiderLocationDiagnostics.record(
          'location.foreground_service.stop_check_failed',
          traceId: traceId,
          details: {'reason': error.toString()},
        );
      }
    }
    _pendingPosition = null;
    _pendingPositionTraceId = null;
    if (mounted) {
      setState(() {
        isOnline = false;
        backgroundStandby = false;
      });
    }
    try {
      await Api.call('/api/rider/offline', method: 'POST');
      RiderLocationDiagnostics.record(
        'rider.offline.confirmed',
        traceId: traceId,
      );
      await prefs.remove('rider_offline_pending');
      if (mounted) setState(() => presenceMessage = '已下线，定位已停止');
    } catch (_) {
      await prefs.setBool('rider_offline_pending', true);
      if (mounted) setState(() => presenceMessage = '本机定位已停止；网络恢复后会同步下线状态');
    }
  }

  Future<void> load({bool silent = false}) async {
    if (!mounted) return;
    final generation = ++_ordersLoadGeneration;
    setState(() {
      if (!silent) loading = true;
      error = '';
    });
    try {
      final d = await Api.call('/api/rider/orders?page=1&size=50');
      final fetched = ((d['list'] as List?) ?? [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();
      if (!mounted || generation != _ordersLoadGeneration) return;
      setState(() {
        // Keep server ordering within each group while showing new tasks first.
        orders = fetched
            .where((o) => o['deliveryStatus'] == 'awaiting_assignment')
            .followedBy(
              fetched.where(
                (o) => o['deliveryStatus'] != 'awaiting_assignment',
              ),
            )
            .toList();
        loading = false;
      });
      RiderLocationDiagnostics.record(
        'order.list.refreshed',
        details: {'count': orders.length, 'silent': silent},
      );
    } catch (e) {
      if (!mounted || generation != _ordersLoadGeneration) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  Future<bool> action(String id, String endpoint, {String? dispatchId}) async {
    try {
      await Api.call(
        '/api/rider/orders/$id/$endpoint',
        method: 'POST',
        body: {'dispatchId': ?dispatchId},
      );
      await load();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
      return false;
    }
  }

  String status(Map<String, dynamic> o) =>
      {
        'awaiting_assignment': '待接单',
        'accepted': '待取货',
        'arrived_store': '待取货',
        'picked_up': '配送中',
        'delivered': '已送达',
      }[o['deliveryStatus']]?.toString() ??
      '配送中';

  Widget actionButton(Map<String, dynamic> o) {
    final s = o['deliveryStatus'];
    if (s == 'awaiting_assignment') {
      final dispatchId = o['dispatchId']?.toString();
      final expiry = (o['expiresAtMillis'] as num?)?.toInt();
      final expired =
          expiry != null && expiry <= DateTime.now().millisecondsSinceEpoch;
      return Wrap(
        spacing: 8,
        children: [
          if (dispatchId != null)
            TextButton(
              onPressed: expired ? null : () => rejectDispatch(dispatchId),
              child: const Text('拒绝派单'),
            ),
          FilledButton(
            onPressed: expired
                ? null
                : () => action(
                    o['orderId'].toString(),
                    'accept',
                    dispatchId: dispatchId,
                  ),
            child: Text(expired ? '邀请已到期' : '接单'),
          ),
        ],
      );
    }
    if (s == 'accepted') {
      return OutlinedButton(
        onPressed: () => action(o['orderId'].toString(), 'arrive-store'),
        child: const Text('我已到店'),
      );
    }
    if (s == 'arrived_store') {
      return FilledButton(
        onPressed: () => action(o['orderId'].toString(), 'pickup'),
        child: const Text('确认已取货'),
      );
    }
    if (s == 'picked_up') {
      return FilledButton(
        onPressed: () => action(o['orderId'].toString(), 'deliver'),
        child: const Text('确认送达'),
      );
    }
    return const Text('配送已完成', style: TextStyle(color: Colors.green));
  }

  Widget orderCard(Map<String, dynamic> o) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '订单 ${o['orderId']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                status(o),
                style: const TextStyle(
                  color: riderGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            o['storeName']?.toString().trim().isNotEmpty == true
                ? o['storeName'].toString()
                : '配送门店',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(o['fulfillmentType'] == 'scheduled_delivery' ? '预约送货' : '小时达'),
          const SizedBox(height: 6),
          Text(o['deliveryAddress']?.toString() ?? '暂无送达地址'),
          if (o['deliverySlotStart'] != null || o['deliverySlotEnd'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '配送时段：${o['deliverySlotStart'] ?? '--:--'} - ${o['deliverySlotEnd'] ?? '--:--'}',
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('配送费：按骑手费率结算'),
          ),
          if (o['expiresAtMillis'] != null &&
              o['deliveryStatus'] == 'awaiting_assignment')
            Text(
              '剩余 ${(((o['expiresAtMillis'] as num).toInt() - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 3600)} 秒确认',
              style: const TextStyle(color: Color(0xffb7791f)),
            ),
          const SizedBox(height: 14),
          Align(alignment: Alignment.centerRight, child: actionButton(o)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('快兔配送'),
      actions: [
        if (pageIndex == 0)
          IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: IndexedStack(
      index: pageIndex,
      children: [
        RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: riderGreen,
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '配送工作台',
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '我的配送任务',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isOnline
                                  ? '在线接单中'
                                  : backgroundStandby
                                  ? '锁屏待唤醒（APNs）'
                                  : '当前已下线',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          if (locationStarting || presenceLoading)
                            const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else
                            Switch.adaptive(
                              value: isOnline || backgroundStandby,
                              onChanged: _toggleOnline,
                              activeThumbColor: Colors.white,
                              activeTrackColor: Colors.green,
                              inactiveTrackColor: Colors.white38,
                            ),
                        ],
                      ),
                      const Text(
                        '上线后持续定位；下线立即停止',
                        style: TextStyle(color: Colors.white70),
                      ),
                      if (presenceMessage.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          presenceMessage,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(color: riderGreen),
                  ),
                ),
              if (error.isNotEmpty)
                Text(error, style: const TextStyle(color: red)),
              if (!loading && error.isEmpty && orders.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: Text('暂无配送任务')),
                ),
              ...orders.map(orderCard),
            ],
          ),
        ),
        const IncomePage(),
        ProfilePage(onBeforeLogout: _goOffline),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: pageIndex,
      onDestinationSelected: (index) => setState(() => pageIndex = index),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          label: '配送',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          label: '收入',
        ),
        NavigationDestination(icon: Icon(Icons.person_outline), label: '我的'),
      ],
    ),
  );
}

class IncomePage extends StatefulWidget {
  const IncomePage({super.key});
  @override
  State<IncomePage> createState() => _IncomePageState();
}

class _IncomePageState extends State<IncomePage> {
  Map<String, dynamic> wallet = {};
  List<Map<String, dynamic>> incomes = [];
  List<Map<String, dynamic>> withdrawals = [];
  bool loading = true;
  String error = '';
  int tab = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final results = await Future.wait([
        Api.call('/api/rider/wallet'),
        Api.call('/api/rider/incomes?page=1&size=50'),
        Api.call('/api/rider/withdrawals?page=1&size=50'),
      ]);
      wallet = results[0];
      incomes = ((results[1]['list'] as List?) ?? [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();
      withdrawals = ((results[2]['list'] as List?) ?? [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String money(dynamic value) =>
      (double.tryParse(value?.toString() ?? '') ?? 0).toStringAsFixed(2);

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: riderGreen,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('可提现余额', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                Text(
                  '¥${money(wallet['availableBalance'])}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '今日收入 ¥${money(wallet['todayIncome'])}',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator(color: riderGreen)),
          ),
        if (error.isNotEmpty) Text(error, style: const TextStyle(color: red)),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('收入明细')),
            ButtonSegment(value: 1, label: Text('提现记录')),
          ],
          selected: {tab},
          onSelectionChanged: (value) => setState(() => tab = value.first),
        ),
        const SizedBox(height: 12),
        if (!loading && error.isEmpty)
          ...(tab == 0 ? incomes : withdrawals).map(
            (item) => Card(
              child: ListTile(
                title: Text(
                  tab == 0 ? '配送订单 ${item['orderId'] ?? ''}' : '微信提现吗',
                ),
                subtitle: Text(
                  item['deliveredAt']?.toString() ??
                      item['createdAt']?.toString() ??
                      '',
                ),
                trailing: Text(
                  '${tab == 0 ? '+' : '-'}¥${money(tab == 0 ? item['totalAmount'] : item['amount'])}',
                  style: TextStyle(
                    color: tab == 0 ? Colors.green : red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        if (!loading &&
            error.isEmpty &&
            (tab == 0 ? incomes : withdrawals).isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(tab == 0 ? '完成配送后收入明细会显示在这里' : '暂无提现记录')),
          ),
      ],
    ),
  );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.onBeforeLogout});
  final Future<void> Function() onBeforeLogout;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> profile = {};
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      profile = await Api.call('/api/user/me');
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> logout({bool withdrawConsent = false}) async {
    await widget.onBeforeLogout();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('rider_token');
    await prefs.remove('rider_location_consent');
    if (withdrawConsent) await prefs.remove(PrivacyConsent.preferenceKey);
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const PrivacyGate(
            configuration: legalConfiguration,
            child: _ConfiguredEntry(),
          ),
        ),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.white,
              backgroundImage: AssetImage(
                'assets/images/kuaintu-rider-logo.png',
              ),
            ),
            title: Text(
              profile['nickname']?.toString().isNotEmpty == true
                  ? profile['nickname'].toString()
                  : '骑手',
            ),
            subtitle: Text(profile['phone']?.toString() ?? '骑手账号'),
          ),
        ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: red)),
          ),
        if (error.isNotEmpty) Text(error, style: const TextStyle(color: red)),
        const SizedBox(height: 12),
        const Card(
          child: ListTile(
            leading: Icon(Icons.security_outlined),
            title: Text('账号资料'),
            subtitle: Text('账号信息由快兔配送平台统一管理'),
          ),
        ),
        const SizedBox(height: 12),
        const LegalLinks(),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_remove_outlined),
            title: const Text('注销骑手服务'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => RiderAccountClosurePage(
                  flow: RiderClosureFlow(_ApiRiderClosureGateway()),
                ),
              ),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => logout(),
          icon: const Icon(Icons.logout),
          label: const Text('退出当前账号'),
        ),
        TextButton(
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('撤回隐私同意'),
                content: const Text(
                  '将停止本机定位并退出登录。撤回同意不会自动删除服务器账号或历史订单；注销骑手服务需要另行申请。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('确认撤回并退出'),
                  ),
                ],
              ),
            );
            if (confirmed == true) await logout(withdrawConsent: true);
          },
          child: const Text('撤回隐私同意并退出'),
        ),
      ],
    ),
  );
}

class RiderAccountClosurePage extends StatefulWidget {
  const RiderAccountClosurePage({super.key, this.flow});

  /// Optional only for isolated widget/flow tests.
  final RiderClosureFlow? flow;

  @override
  State<RiderAccountClosurePage> createState() =>
      _RiderAccountClosurePageState();
}

class _RiderAccountClosurePageState extends State<RiderAccountClosurePage> {
  final code = TextEditingController();
  bool confirmed = false, running = false;
  String message = '';

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (running) return;
    setState(() {
      running = true;
      message = '';
    });
    try {
      await action();
      if (mounted) setState(() {});
    } catch (_) {
      // Never display a verification code or credential from exception text.
      if (mounted) {
        setState(() => message = '操作未完成，请检查网络或联系运营人员；未确认成功前不会显示注销完成。');
      }
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final flow = widget.flow;
    final enabled = flow != null && !running && flow.requestId == null;
    return Scaffold(
      appBar: AppBar(title: const Text('注销骑手服务')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('仅申请注销快兔配送服务身份，不删除快兔生鲜账号及历史订单权益。'),
          const SizedBox(height: 12),
          const Text('需先核对配送中任务、有效派单、余额、结算及争议，并核验本人身份。提交申请不等于立即注销完成。'),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '提交后由运营人员复核；受理不代表注销完成。完成后将关闭骑手服务身份、停止派单并使旧登录令牌失效。生鲜共享账号、历史订单及依法须保留的财务凭证不会因本申请直接删除。',
            ),
          ),
          OutlinedButton(
            onPressed: enabled ? () => _run(flow.check) : null,
            child: const Text('1. 检查注销条件'),
          ),
          if (flow?.checked == true && flow!.blockers.isNotEmpty)
            ...flow.blockers.map((reason) => Text(reason)),
          OutlinedButton(
            onPressed: enabled && flow.checked && flow.blockers.isEmpty
                ? () => _run(flow.sendCode)
                : null,
            child: const Text('2. 获取注销专用验证码'),
          ),
          TextField(
            controller: code,
            enabled: enabled && flow.codeSent,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: '注销专用验证码'),
          ),
          CheckboxListTile(
            value: confirmed,
            onChanged: enabled
                ? (value) => setState(() => confirmed = value ?? false)
                : null,
            title: const Text('我确认申请注销骑手服务身份，保留生鲜账号权益'),
          ),
          FilledButton(
            onPressed: enabled && flow.codeSent && confirmed
                ? () => _run(() => flow.submit(code.text, confirmed: confirmed))
                : null,
            child: const Text('3. 提交注销申请'),
          ),
          if (flow?.requestId != null)
            Text('申请已受理，编号：${flow!.requestId}。这不代表注销已完成。'),
          if (message.isNotEmpty) Text(message),
          const LegalLinks(),
        ],
      ),
    );
  }
}
