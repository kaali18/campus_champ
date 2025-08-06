import 'package:campus_champ/screens/admin_screen.dart';
import 'package:campus_champ/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:campus_champ/providers/auth_provider.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';


void main() {
  runApp(TAPAmbassadorApp());
}

class TAPAmbassadorApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'TAP Ambassador',
        theme: ThemeData(
          primarySwatch: Colors.blue,
          visualDensity: VisualDensity.adaptivePlatformDensity,
        ),
        home: SplashScreen(),
        routes: {
          '/login': (context) => LoginScreen(),
          
          '/dashboard': (context) => DashboardScreen(),
          '/admin': (context) => AdminDashboard(),
        },
      ),
    );
  }
}