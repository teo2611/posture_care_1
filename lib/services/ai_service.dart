import 'dart:convert';
import 'package:http/http.dart' as http;

class AIService {
  // URL de tu backend local
  static const API_URL = 'http://10.0.2.2:3000/api/ai';
  static const API_KEY = '12345'; // puedes dejarla aunque no la uses en backend

  static Future<String> solicitarRecomendaciones(String contexto) async {
    final resp = await http.post(
      Uri.parse('$API_URL/recomendaciones'),
      body: jsonEncode({'contexto': contexto}),
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': API_KEY,
      },
    );

    print("Respuesta del backend: ${resp.body}");

    if (resp.statusCode == 200) {
      return jsonDecode(resp.body)['texto'] ?? 'Sin respuesta';
    }
    return 'Error al pedir recomendaciones';
  }

  static Future<String> chatDolorMuscular(String mensaje) async {
    final resp = await http.post(
      Uri.parse('$API_URL/chat'),
      body: jsonEncode({'mensaje': mensaje}),
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': API_KEY,
      },
    );

    print("Respuesta del backend: ${resp.body}");

    if (resp.statusCode == 200) {
      return jsonDecode(resp.body)['respuesta'] ?? 'Sin respuesta';
    }
    return 'Error en el chatbot';
  }
}
