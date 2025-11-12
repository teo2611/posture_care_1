import 'package:flutter/material.dart';
import 'package:posture_care_1/services/esp32_service.dart';
import 'package:provider/provider.dart';

// Páginas
import 'pages/home_page.dart';
import 'pages/historial_page.dart';
import 'pages/config_page.dart';
import 'pages/recomendaciones_page.dart';
import 'pages/chatbot_page.dart';
import 'pages/login_page.dart'; // pantalla de login

void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ESP32Service(wsUri: 'ws://172.16.6.202:81'),
        ),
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
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF1B292C),
        scaffoldBackgroundColor: Colors.white,
      ),
      // Inicia en LoginPage y definimos ruta '/home' para MainScaffold
      initialRoute: '/',
      routes: {
        '/': (ctx) => const LoginPage(),
        '/home': (ctx) => const MainScaffold(),
      },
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
        backgroundColor: const Color(0xFF81A7AC),
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        showUnselectedLabels: true,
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
