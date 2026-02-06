// screens/signup_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final AuthService _auth = AuthService();
  late AnimationController _controller;
  late Animation<double> _opacityAnimation;
  late Animation<double> _translateAnimation;

  String _fullName = '';
  String _badgeNumber = '';
  String _station = '';
  String _email = '';
  String _password = '';
  String _phoneNumber = '';
  bool _isLoading = false;
  bool _showSuccess = false;
  String? _errorMessage;

  // Police stations list - all districts of Bangladesh
  final List<String> _policeStations = [
    // Dhaka Division
    'Dhaka', 'Gazipur', 'Narayanganj', 'Tangail', 'Mymensingh', 'Kishoreganj',
    'Manikganj', 'Munshiganj', 'Narsingdi', 'Faridpur', 'Gopalganj', 'Madaripur',
    'Rajbari', 'Shariatpur', 'Jamalpur', 'Netrokona', 'Sherpur',
    // Chittagong Division
    'Chittagong', 'Cox\'s Bazar', 'Bandarban', 'Rangamati', 'Khagrachari',
    'Feni', 'Lakshmipur', 'Comilla', 'Chandpur', 'Brahmanbaria', 'Noakhali',
    // Rajshahi Division
    'Rajshahi', 'Natore', 'Naogaon', 'Nawabganj', 'Bogura', 'Pabna',
    'Sirajganj', 'Joypurhat',
    // Khulna Division
    'Khulna', 'Jessore', 'Jhenaidah', 'Magura', 'Narail', 'Bagerhat',
    'Satkhira', 'Kushtia', 'Chuadanga', 'Meherpur',
    // Barisal Division
    'Barisal', 'Bhola', 'Patuakhali', 'Pirojpur', 'Jhalokati', 'Barguna',
    // Sylhet Division
    'Sylhet', 'Moulvibazar', 'Habiganj', 'Sunamganj',
    // Rangpur Division
    'Rangpur', 'Dinajpur', 'Thakurgaon', 'Panchagarh', 'Nilphamari',
    'Lalmonirhat', 'Kurigram', 'Gaibandha',
  ];

  @override
  void initState() {
    super.initState();
    _policeStations.sort();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _opacityAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0, 0.5, curve: Curves.easeInOut)),
    );

    _translateAnimation = Tween<double>(begin: 50, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.3, 1, curve: Curves.easeOutBack)),
    );

    SchedulerBinding.instance.addPostFrameCallback((_) => _controller.forward());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
      _formKey.currentState!.save();

      try {
        await _auth.signUpWithEmailAndPassword(
            _email, _password, _fullName, _badgeNumber, _station, _phoneNumber);

        setState(() => _showSuccess = true);
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pushReplacementNamed(context, '/login');
      } on Exception catch (e) {
        setState(() => _errorMessage = e.toString());
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            children: [
              Container(
                decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.topRight,
                      radius: 1.5,
                      colors: [Colors.grey, Colors.black],
                    )),
              ),

              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Transform.translate(
                    offset: Offset(0, _translateAnimation.value),
                    child: Opacity(
                      opacity: _opacityAnimation.value,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 40),
                          const Center(
                            child: Text(
                              'POLICE REGISTRATION',
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: Text(
                              'Justice Link - Police Portal',
                              style: TextStyle(
                                color: Colors.grey[400],
                                fontSize: 14,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),

                          if (_errorMessage != null)
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 20),
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.red.withOpacity(0.3)),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(color: Colors.red),
                                textAlign: TextAlign.center,
                              ),
                            ),

                          if (_showSuccess)
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 20),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.green.withOpacity(0.3)),
                              ),
                              child: const Text(
                                'Account created successfully!\nRedirecting to login...',
                                style: TextStyle(color: Colors.green),
                                textAlign: TextAlign.center,
                              ),
                            ),

                          Form(
                            key: _formKey,
                            child: Column(
                              children: [
                                _buildTextField(
                                  label: 'Full Name',
                                  icon: Icons.person,
                                  validator: (value) => value!.isEmpty ? 'Required' : null,
                                  onSaved: (value) => _fullName = value!,
                                ),
                                const SizedBox(height: 16),
                                _buildTextField(
                                  label: 'Badge Number',
                                  icon: Icons.badge,
                                  validator: (value) => value!.isEmpty ? 'Required' : null,
                                  onSaved: (value) => _badgeNumber = value!,
                                ),
                                const SizedBox(height: 16),
                                _buildStationDropdown(),
                                const SizedBox(height: 16),
                                _buildTextField(
                                  label: 'Email',
                                  icon: Icons.email,
                                  keyboardType: TextInputType.emailAddress,
                                  validator: (value) {
                                    if (value!.isEmpty) return 'Required';
                                    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
                                      return 'Enter valid email';
                                    }
                                    return null;
                                  },
                                  onSaved: (value) => _email = value!,
                                ),
                                const SizedBox(height: 16),
                                _buildTextField(
                                  label: 'Phone Number',
                                  icon: Icons.phone,
                                  keyboardType: TextInputType.phone,
                                  validator: (value) {
                                    if (value!.isEmpty) return 'Required';
                                    if (!RegExp(r'^[0-9]{11,15}$').hasMatch(value)) {
                                      return 'Enter valid phone number';
                                    }
                                    return null;
                                  },
                                  onSaved: (value) => _phoneNumber = value!,
                                ),
                                const SizedBox(height: 16),
                                _buildTextField(
                                  label: 'Password',
                                  icon: Icons.lock,
                                  obscureText: true,
                                  validator: (value) => value!.length < 6
                                      ? 'Minimum 6 characters'
                                      : null,
                                  onSaved: (value) => _password = value!,
                                ),
                                const SizedBox(height: 30),
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.blue,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 5,
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                        : const Text(
                                      'REGISTER',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextButton(
                                  onPressed: () {
                                    Navigator.pushReplacementNamed(context, '/login');
                                  },
                                  child: const Text(
                                    'Already have an account? Login',
                                    style: TextStyle(color: Colors.blue),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required IconData icon,
    required String? Function(String?) validator,
    required void Function(String?) onSaved,
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: TextFormField(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.grey[400]),
          prefixIcon: Icon(icon, color: Colors.blue),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        style: const TextStyle(color: Colors.white),
        validator: validator,
        onSaved: onSaved,
        keyboardType: keyboardType,
        obscureText: obscureText,
      ),
    );
  }

  Widget _buildStationDropdown() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: DropdownButtonFormField<String>(
        value: _station.isNotEmpty ? _station : null,
        decoration: InputDecoration(
          labelText: 'Select Police Station Area',
          labelStyle: TextStyle(color: Colors.grey[400]),
          prefixIcon: const Icon(Icons.location_city, color: Colors.blue),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        dropdownColor: const Color(0xFF1E1E1E),
        style: const TextStyle(color: Colors.white),
        icon: const Icon(Icons.arrow_drop_down, color: Colors.blue),
        isExpanded: true,
        menuMaxHeight: 300,
        items: _policeStations.map((String station) {
          return DropdownMenuItem<String>(
            value: station,
            child: Text(
              station,
              style: const TextStyle(color: Colors.white),
            ),
          );
        }).toList(),
        onChanged: (String? value) {
          setState(() {
            _station = value ?? '';
          });
        },
        validator: (value) => value == null || value.isEmpty ? 'Please select your station' : null,
        onSaved: (value) => _station = value ?? '',
      ),
    );
  }
}