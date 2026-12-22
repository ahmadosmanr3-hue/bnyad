import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrify/services/api_service.dart';
import 'demo_fixtures.dart';
import 'demo_guard.dart';

/// All responses stay in this isolated preview. No real HTTP transport/API key.
class DemoBackend {
  static const baseUrl = 'https://bnyad-demo.invalid/api';
  static const token = 'fictional-local-demo-session';
  final SharedPreferences preferences;
  late Map<String, dynamic> data;
  late final http.Client client;

  DemoBackend(this.preferences) {
    requireDemoDebugBuild();
    final saved = preferences.getString('demo_backend_v1');
    try {
      data = saved == null
          ? demoSeed()
          : jsonDecode(saved) as Map<String, dynamic>;
    } catch (_) {
      data = demoSeed();
    }
    client = MockClient(handle);
  }

  Map<String, dynamic> get profile => data['profile'] as Map<String, dynamic>;
  Map<String, dynamic> get user => {
    'id': 909009,
    'name': 'BNYAD Demo User',
    'phone': '+9647700000010',
    'profile': profile,
  };

  Future<void> persist() =>
      preferences.setString('demo_backend_v1', jsonEncode(data));

  Future<void> reset() async {
    data = demoSeed();
    await persist();
  }

  Future<void> seedLocalHistory() async {
    if (preferences.containsKey('weight_history')) return;
    final today = DateTime.now();
    await preferences.setString(
      'weight_history',
      jsonEncode({
        for (var day = 13; day >= 0; day--)
          demoDate(today.subtract(Duration(days: day))): 75.0 + day * 0.06,
      }),
    );
  }

  http.Response _reply(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request request) async {
    // Also intercept barcode-provider requests; never fall back to real HTTP.
    if (request.url.origin != Uri.parse(baseUrl).origin ||
        !request.url.path.startsWith('/api/')) {
      return _reply({
        'message': 'External requests are disabled in Demo Mode.',
      }, 404);
    }
    final path = request.url.path.substring(4);
    final method = request.method;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (path == '/catalog' && method == 'GET') {
      final snapshot =
          jsonDecode(await rootBundle.loadString('assets/catalog/catalog.json'))
              as Map<String, dynamic>;
      return _reply({...snapshot, 'revision': snapshot['revision'] ?? 1});
    }
    if (path == '/auth/check-phone') {
      return _reply({'registered': !body['phone'].toString().endsWith('11')});
    }
    if (path == '/auth/request-otp') {
      return _reply({
        'message': 'Demo only: use code 123456. No SMS was sent.',
      });
    }
    if (path == '/auth/login' || path == '/auth/verify-otp') {
      if (path.endsWith('verify-otp') && body['code'] != '123456') {
        return _reply({'message': 'Demo verification code is 123456.'}, 422);
      }
      // Never retain supplied phone numbers, passwords, names or image bytes.
      return _reply({'token': token, 'user': user});
    }
    if (request.headers['Authorization'] != 'Bearer $token') {
      return _reply({'message': 'Demo session required.'}, 401);
    }
    if (path == '/favorites') {
      final favorites = Map<String, dynamic>.from(
        data['favorites_v2'] as Map? ?? {},
      );
      final versions = Map<String, dynamic>.from(
        data['favorite_versions'] as Map? ?? {},
      );
      final revision = (data['favorite_revision'] as num? ?? 0).toInt();
      if (method == 'GET') {
        return _reply({
          'revision': revision,
          'data': favorites.values.toList(),
          'versions': versions,
        });
      }
      if (method == 'POST') {
        for (final f in body['favorites'] as List? ?? []) {
          final key = f['foodId'] ?? f['id'];
          if (!versions.containsKey(key)) {
            favorites[key] = f;
            versions[key] = 1;
          }
        }
      } else if (method == 'PUT') {
        final key = body['foodId'] as String;
        if (body['expectedVersion'] != (versions[key] ?? 0)) {
          return _reply({'message': 'Demo revision conflict'}, 409);
        }
        versions[key] = (versions[key] as num? ?? 0).toInt() + 1;
        if (body['favorite'] == true) {
          favorites[key] = body['template'];
        } else {
          favorites.remove(key);
        }
      }
      data['favorites_v2'] = favorites;
      data['favorite_versions'] = versions;
      data['favorite_revision'] = revision + 1;
      await persist();
      return _reply(
        method == 'POST'
            ? {'ok': true}
            : {
                'canonicalId': body['foodId'],
                'favorite': body['favorite'],
                'version': versions[body['foodId']],
                'revision': revision + 1,
                'data': favorites[body['foodId']],
              },
      );
    }
    switch ((method, path)) {
      case ('GET', '/auth/me'):
        return _reply({'data': user});
      case ('POST', '/auth/logout'):
        return _reply({'ok': true});
      case ('DELETE', '/auth/delete-account'):
        await reset();
        return _reply({'ok': true});
      case ('GET', '/profile'):
        return _reply({'data': profile});
      case ('PUT', '/profile'):
        profile.addAll(body);
        await persist();
        return _reply({'data': profile});
      case ('GET', '/logs'):
        final date = request.url.queryParameters['date'];
        return _reply({
          'data': (data['logs'] as List)
              .where((row) => row['logged_at'] == date)
              .toList(),
        });
      case ('POST', '/logs'):
        final row = {...body, 'id': 'demo-${data['nextId']}'};
        data['nextId'] = (data['nextId'] as int) + 1;
        (data['logs'] as List).add(row);
        await persist();
        return _reply({'data': row}, 201);
      case ('POST', '/logs/scan'):
        // Fictional preview only. Production always uses the authenticated
        // server transaction; never send fixture data through a real transport.
        final snapshot =
            jsonDecode(
                  await rootBundle.loadString('assets/catalog/catalog.json'),
                )
                as Map;
        final foods = {
          for (final raw in snapshot['foods'] as List)
            raw['id'].toString(): FoodItem.fromJson(
              Map<String, dynamic>.from(raw),
            ),
        };
        final draft = ScanMealDraft(
          title: body['title']?.toString() ?? '',
          mode: body['mode']?.toString() ?? '',
        );
        for (final row in body['items'] as List? ?? []) {
          final f = foods[row['id']];
          if (f == null || f.nutritionUnit != row['unit']) {
            return _reply({'message': 'Invalid fixture food'}, 422);
          }
          draft.items.add(
            ScanFoodPortion(f, (row['amount'] as num?)?.toDouble()),
          );
        }
        if (body['confirmed'] != true || !draft.valid) {
          return _reply({'message': 'Review required'}, 422);
        }
        final receipts = Map<String, dynamic>.from(
          data['scan_receipts'] as Map? ?? {},
        );
        final key = body['requestId'].toString();
        if (receipts[key] != null) return _reply({'data': receipts[key]}, 201);
        final saved = <Map<String, dynamic>>[];
        for (final p in draft.items) {
          final row = {
            'id': 'demo-${data['nextId']}',
            'external_food_id': p.food.id,
            'name': draft.mode == 'dish'
                ? draft.title
                : p.food.getLocalizedName(body['lang'].toString()),
            'amount': p.amount,
            'amount_unit': p.food.nutritionUnit,
            ...p.totals,
            if (body['meal_type'] != null) 'meal_type': body['meal_type'],
            'logged_at': body['logged_at'],
            'consumed_at': body['consumed_at'],
          };
          data['nextId'] = (data['nextId'] as int) + 1;
          saved.add(row);
        }
        (data['logs'] as List).addAll(saved);
        receipts[key] = saved;
        data['scan_receipts'] = receipts;
        await persist();
        return _reply({'data': saved, 'totals': draft.totals}, 201);
      case ('GET', '/water'):
        return _reply({
          'data': {
            'glasses': data['water'][request.url.queryParameters['date']] ?? 0,
          },
        });
      case ('PUT', '/water'):
        data['water'][body['log_date']] = body['glasses'];
        await persist();
        return _reply({'ok': true});
      case ('POST', '/weights'):
        (data['weights'] as List).add(body);
        await persist();
        return _reply({'ok': true}, 201);
      case ('GET', '/meal-plan'):
        return _reply({
          'data': {'plan': data['plan']},
        });
      case ('PUT', '/meal-plan'):
        data['plan'] = body['plan'];
        await persist();
        return _reply({'ok': true});
      case ('GET', '/subscription'):
        return _reply({
          'isPremium': data['premium'],
          'plan': 'DEMO — no purchase',
          'daysLeft': 365,
        });
      case ('GET', '/notifications'):
        return _reply({'data': []});
      case ('GET', '/ai/consent'):
        return _reply({
          'available': true, // Simulated fixtures only; never a Google request.
          'enabled': data['consent'],
          'version': ApiService.aiConsentVersion,
        });
      case ('PUT', '/ai/consent'):
        data['consent'] = body['enabled'] == true;
        await persist();
        return _reply({
          'enabled': data['consent'],
          'version': ApiService.aiConsentVersion,
        });
      case ('POST', '/ai/generate'):
        if (data['consent'] != true || data['premium'] != true) {
          return _reply({
            'code': 'consent_required',
            'message': 'Enable simulated consent and demo premium first.',
          }, 403);
        }
        final result = demoAiResponse(
          body['operation'].toString(),
          Map<String, dynamic>.from(body['input'] ?? {}),
        );
        return result == null
            ? _reply({
                'code': 'unavailable',
                'message': 'This operation is not simulated.',
              }, 503)
            : _reply({'data': result, 'simulated': true});
    }
    if (method == 'DELETE' && path.startsWith('/logs/')) {
      (data['logs'] as List).removeWhere(
        (row) => row['id'].toString() == path.substring(6),
      );
      await persist();
      return _reply({'ok': true});
    }
    return _reply({'message': 'Not implemented in the local demo.'}, 404);
  }
}
