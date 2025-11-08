import 'package:flutter/material.dart';
import 'package:posture_care_1/services/esp32_service.dart';
import 'package:provider/provider.dart';
import 'pages/home_page.dart';
import 'pages/historial_page.dart';
import 'pages/config_page.dart';
import 'pages/recomendaciones_page.dart';
import 'pages/chatbot_page.dart';

void main() {
  runApp(
    
    MultiProvider(
      
      providers: [
        ChangeNotifierProvider(
          create: (_) => ESP32Service(wsUri: 'ws://172.16.2.176:81'), // <- pon aquí la IP real de tu ESP32
        ),
        // otros providers...
      ],
      child: const MyApp(),
    ),
  );
}
class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Posture Care',
      home: const MainScaffold(), // <-- mostrar el scaffold principal con la barra inferior
      debugShowCheckedModeBanner: false,
    );
  }
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  final List<Widget> _pages = const [
    HomePage(),
    HistorialPage(),
    ConfigPage(),
    RecomendacionesPage(),
    ChatbotPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        type: BottomNavigationBarType.fixed,
        backgroundColor: const Color(0xFF81A7AC), // 👈 color de fondo
        selectedItemColor: Colors.white, // color del ítem seleccionado
        unselectedItemColor: Colors.white70, // color de ítems no seleccionados
        showUnselectedLabels: true, // para mostrar los textos también en los no seleccionados
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Principal'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'Historial'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Config'),
          BottomNavigationBarItem(icon: Icon(Icons.health_and_safety), label: 'Recomend.'),
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chatbot'),
        ],
      ),
    );
  }
}
