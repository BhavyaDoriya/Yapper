import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LLMService {
  static const _secureStorage = FlutterSecureStorage();
  
  static const String _providerKey = 'llm_provider';
  static const String _modelKey = 'llm_model';
  static const String _apiKeyKey = 'custom_api_key'; // Used in secure storage

  static const String defaultProxyUrl = 'https://vocab-proxy-three.vercel.app/api/generate';
  static const String defaultProxyModel = 'openai/gpt-oss-120b';

  // Provider definitions
  static const List<String> providers = [
    'Proxy (Default)',
    'OpenAI',
    'Groq',
    'OpenRouter',
    'Gemini'
  ];

  static String _getBaseUrl(String provider) {
    switch (provider) {
      case 'OpenAI':
        return 'https://api.openai.com/v1';
      case 'Groq':
        return 'https://api.groq.com/openai/v1';
      case 'OpenRouter':
        return 'https://openrouter.ai/api/v1';
      case 'Gemini':
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
      default:
        return '';
    }
  }

  static Future<String> getProvider() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_providerKey) ?? 'Proxy (Default)';
  }

  static Future<void> setProvider(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_providerKey, provider);
  }

  static Future<String> getModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_modelKey) ?? '';
  }

  static Future<void> setModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelKey, model);
  }

  static Future<String?> getApiKey() async {
    return await _secureStorage.read(key: _apiKeyKey);
  }

  static Future<void> setApiKey(String? apiKey) async {
    if (apiKey == null || apiKey.trim().isEmpty) {
      await _secureStorage.delete(key: _apiKeyKey);
    } else {
      await _secureStorage.write(key: _apiKeyKey, value: apiKey.trim());
    }
  }

  // Fetch available models from the provider
  static Future<List<String>> fetchModels(String provider, String apiKey) async {
    if (provider == 'Proxy (Default)') return [];
    
    final baseUrl = _getBaseUrl(provider);
    if (baseUrl.isEmpty) return [];

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/models'),
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['data'] != null && data['data'] is List) {
          return (data['data'] as List)
              .map((m) => m['id'].toString())
              .toList();
        }
      } else {
        // Fallback for Gemini or others that might not support /models with OpenAI endpoint correctly
        if (provider == 'Gemini') {
           final geminiResponse = await http.get(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey'));
           if (geminiResponse.statusCode == 200) {
              final geminiData = jsonDecode(geminiResponse.body);
              if (geminiData['models'] != null) {
                 return (geminiData['models'] as List).map((m) => m['name'].toString().replaceFirst('models/', '')).toList();
              }
           }
        }
      }
    } catch (e) {
      print("Error fetching models: $e");
    }
    return [];
  }

  // Generic generation method for all AI calls
  static Future<http.Response> callLLM({
    required String systemPrompt,
    required String userPrompt,
    double temperature = 1.0,
  }) async {
    final provider = await getProvider();
    final apiKey = await getApiKey();
    String model = await getModel();

    if (provider == 'Proxy (Default)' || apiKey == null || apiKey.isEmpty) {
      // Use Proxy
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) throw Exception("Unauthorized: No secure session found.");
      final token = session.accessToken;

      return await http.post(
        Uri.parse(defaultProxyUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          "model": model.isNotEmpty ? model : defaultProxyModel,
          "response_format": {"type": "json_object"},
          "messages": [
            {"role": "system", "content": systemPrompt},
            {"role": "user", "content": userPrompt}
          ],
          "temperature": temperature,
        }),
      );
    } else {
      // Use Custom Provider directly
      final baseUrl = _getBaseUrl(provider);
      
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      };
      
      if (provider == 'OpenRouter') {
        headers['HTTP-Referer'] = 'https://vocab.app'; 
        headers['X-Title'] = 'Vocab App';
      }

      return await http.post(
        Uri.parse('$baseUrl/chat/completions'),
        headers: headers,
        body: jsonEncode({
          "model": model,
          "response_format": {"type": "json_object"},
          "messages": [
            {"role": "system", "content": systemPrompt},
            {"role": "user", "content": userPrompt}
          ],
          "temperature": temperature,
        }),
      );
    }
  }

  // Unified generation method for vocabulary
  static Future<http.Response> generateVocabulary({
    required int count,
    required String activeCategory,
    required List<String> seenWords,
  }) async {
    final systemPrompt = "You are an AI vocabulary generator. You MUST return a JSON object containing a single key called 'words'. The value of 'words' MUST be an array of exactly $count unique JSON objects. Each object must have these four keys: 'word' (string, lowercase), 'definition' (string, simple everyday language), 'examples' (array of 2 strings), 'synonyms' (array of 3 strings).";
    final userPrompt = "Category: $activeCategory. CRITICAL: Do NOT generate any of these words: ${seenWords.join(', ')}.";

    return callLLM(systemPrompt: systemPrompt, userPrompt: userPrompt, temperature: 1.0);
  }
}
