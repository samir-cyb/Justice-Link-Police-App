import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart';
import 'timeline_screen.dart';
import 'emergency_screen.dart';
import 'investigation_tab_screen.dart';
import 'profile_screen.dart';

class MainScreen extends StatefulWidget {
  final String? initialEmergencyId;
  final LatLng? initialEmergencyLocation;

  const MainScreen({
    super.key,
    this.initialEmergencyId,
    this.initialEmergencyLocation,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);

    // If opened from emergency alert, go to emergency tab
    if (widget.initialEmergencyId != null) {
      _tabController.index = 1; // Emergency tab

      // Wait for build to complete then show the specific emergency
      SchedulerBinding.instance.addPostFrameCallback((_) {
        // You can add additional logic here to focus the specific emergency
      });
    }

    _tabController.addListener(() {
      setState(() {
        _currentIndex = _tabController.index;
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TabBarView(
        controller: _tabController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          const TimelineScreen(),        // Tab 0: Reports
          EmergencyScreen(
            focusEmergencyId: widget.initialEmergencyId,
            focusLocation: widget.initialEmergencyLocation,
          ),       // Tab 1: Emergency
          const InvestigationTabScreen(), // Tab 2: Cases
          const ProfileScreen(),         // Tab 3: Profile
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.blue[900]!, Colors.black],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.5),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: SafeArea(
          child: TabBar(
            controller: _tabController,
            indicatorColor: Colors.blueAccent,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            tabs: [
              Tab(
                icon: Icon(
                  Icons.assignment,
                  color: _currentIndex == 0 ? Colors.blue : Colors.white54,
                ),
                text: 'Reports',
              ),
              Tab(
                icon: Badge(
                  isLabelVisible: widget.initialEmergencyId != null,
                  child: Icon(
                    Icons.emergency,
                    color: _currentIndex == 1 ? Colors.red : Colors.white54,
                  ),
                ),
                text: 'Emergency',
              ),
              Tab(
                icon: Icon(
                  Icons.work,
                  color: _currentIndex == 2 ? Colors.orange : Colors.white54,
                ),
                text: 'Cases',
              ),
              Tab(
                icon: Icon(
                  Icons.person,
                  color: _currentIndex == 3 ? Colors.green : Colors.white54,
                ),
                text: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}