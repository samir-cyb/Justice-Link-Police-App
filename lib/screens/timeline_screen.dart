// screens/timeline_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'dart:math' as math;

import '../services/auth_service.dart';

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen>
    with TickerProviderStateMixin {
  final SupabaseClient _supabase = Supabase.instance.client;

  int _selectedMainTab = 0; // 0: My Area, 1: All Bangladesh, 2: Search Area (NEW)
  int _selectedCategory = 0;

  // NEW: Search related variables
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<String> _searchSuggestions = [];
  String? _selectedSearchArea;
  bool _showSuggestions = false;

  // NEW: Bangladesh location data for search (same as citizen app)
  static const Map<String, List<String>> bangladeshLocationData = {
    'Dhaka': ['Mirpur', 'Uttara', 'Dhanmondi', 'Gulshan', 'Banani', 'Motijheel', 'Shahbagh', 'Farmgate', 'Mohakhali', 'Tejgaon', 'Khilgaon', 'Shyamoli', 'Mohammadpur', 'Lalbagh', 'Old Dhaka', 'Jatrabari', 'Demra', 'Sabujbagh'],
    'Chittagong': ['Agrabad', 'GEC', 'Kotwali', 'Chandgaon', 'Halishahar', 'Panchlaish', 'Khulshi', 'Pahartali', 'Bakalia', 'Double Mooring', 'Bayezid', 'Patenga'],
    'Sylhet': ['Sylhet City', 'Zindabazar', 'Mirabazar', 'Kumarpara', 'Bandarbazar', 'Subhanighat', 'Mogalbazar', 'Pathantula', 'Tilagor', 'Mazar Road'],
    'Rajshahi': ['Rajshahi City', 'Shaheb Bazar', 'Kazla', 'Binodpur', 'New Market', 'Motinagar', 'Horagram', 'Boroigram', 'Shapura', 'Budhpara'],
    'Khulna': ['Khulna City', 'Sonadanga', 'Daulatpur', 'Khalishpur', 'Boyra', 'Labanchara', 'Rupsha', 'Siramani', 'Moylapota', 'Tootpara'],
    'Barisal': ['Barisal City', 'Nattullabad', 'Alekkanda', 'Kawnia', 'Chandmari', 'Rupatali', 'Sadar Road', 'Natun Bazar', 'Guthia', 'Kashipur'],
    'Rangpur': ['Rangpur City', 'Lalbag', 'Haridebpur', 'Mithapukur', 'Pirgachha', 'Badarganj', 'Kawran Bazar', 'Station Road', 'College Para', 'Shapla Chatwar'],
    'Gazipur': ['Gazipur City', 'Konabari', 'Kaliakoir', 'Kapasia', 'Sreepur', 'Boro Bari', 'Chandana', 'Bhawal', 'Joydebpur', 'Rajendrapur'],
    'Narayanganj': ['Narayanganj City', 'Fatullah', 'Bandar', 'Rupganj', 'Araihazar', 'Sonargaon', 'Madanganj', 'Chashara', 'Signboard', 'Kachpur'],
    'Comilla': ['Comilla City', 'Kandirpar', 'Shashongachha', 'Dhormoshoshor', 'Cantonment', 'Boro Para', 'Chawk Bazar', 'Tomsom Bridge', 'Bibir Bazar', 'Sholoshahar'],
  };

  // NEW: Bangla to English mapping for common areas
  static const Map<String, String> banglaToEnglish = {
    'মিরপুর': 'Mirpur',
    'উত্তরা': 'Uttara',
    'ধানমন্ডি': 'Dhanmondi',
    'গুলশান': 'Gulshan',
    'বনানী': 'Banani',
    'মতিঝিল': 'Motijheel',
    'শাহবাগ': 'Shahbagh',
    'ফার্মগেট': 'Farmgate',
    'মোহাম্মদপুর': 'Mohammadpur',
    'লালবাগ': 'Lalbagh',
    'পুরান ঢাকা': 'Old Dhaka',
    'আগ্রাবাদ': 'Agrabad',
    'চট্টগ্রাম': 'Chittagong',
    'ঢাকা': 'Dhaka',
    'সিলেট': 'Sylhet',
    'রাজশাহী': 'Rajshahi',
    'খুলনা': 'Khulna',
    'বরিশাল': 'Barisal',
    'রংপুর': 'Rangpur',
    'গাজীপুর': 'Gazipur',
    'নারায়ণগঞ্জ': 'Narayanganj',
    'কুমিল্লা': 'Comilla',
  };

  final List<Map<String, dynamic>> _offlineCategories = [
    {'id': 0, 'name': 'All', 'icon': Icons.all_inclusive, 'color': Colors.white},
    {'id': 1, 'name': 'Killing', 'icon': Icons.warning, 'color': Colors.red},
    {'id': 2, 'name': 'Theft', 'icon': Icons.money_off, 'color': Colors.orange},
    {'id': 3, 'name': 'Bribery', 'icon': Icons.account_balance, 'color': Colors.yellow},
    {'id': 4, 'name': 'Assault', 'icon': Icons.gavel, 'color': Colors.blue},
    {'id': 5, 'name': 'Vandalism', 'icon': Icons.broken_image, 'color': Colors.purple},
    {'id': 6, 'name': 'Robbery', 'icon': Icons.security, 'color': Colors.cyan},
    {'id': 7, 'name': 'Kidnapping', 'icon': Icons.person_off, 'color': Colors.pink},
  ];

  List<Map<String, dynamic>> _reports = [];
  bool _isLoading = true;
  String? _policeStation;
  String _sortMode = 'priority';

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  final ScrollController _scrollController = ScrollController();

  final Map<String, bool> _sensitiveContentRevealed = {};

  StreamSubscription<List<Map<String, dynamic>>>? _reportsSubscription;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _loadPoliceStation();
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _scrollController.dispose();
    _reportsSubscription?.cancel();
    // NEW: Dispose search controllers
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  // NEW: Search functionality methods
  void _onSearchChanged(String value) {
    if (value.isEmpty) {
      setState(() {
        _searchSuggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    final suggestions = <String>[];
    final lowerValue = value.toLowerCase();

    // Check if input is Bangla and convert to English for matching
    String searchTerm = value;
    String? englishEquivalent = banglaToEnglish[value];
    if (englishEquivalent != null) {
      searchTerm = englishEquivalent;
    }

    final lowerSearchTerm = searchTerm.toLowerCase();

    // Search through all locations
    for (final district in bangladeshLocationData.keys) {
      // Check district name
      if (district.toLowerCase().contains(lowerSearchTerm) ||
          district.toLowerCase().contains(lowerValue)) {
        suggestions.add('$district (District)');
      }

      // Check areas within district
      for (final area in bangladeshLocationData[district]!) {
        if (area.toLowerCase().contains(lowerSearchTerm) ||
            area.toLowerCase().contains(lowerValue)) {
          suggestions.add('$area, $district');
        }
      }
    }

    // Also check reverse mapping (English to Bangla)
    for (final entry in banglaToEnglish.entries) {
      if (entry.value.toLowerCase().contains(lowerValue) ||
          entry.key.contains(value)) {
        if (!suggestions.any((s) => s.contains(entry.value))) {
          suggestions.add('${entry.value} (${entry.key})');
        }
      }
    }

    setState(() {
      _searchSuggestions = suggestions.take(10).toList(); // Limit to 10 suggestions
      _showSuggestions = suggestions.isNotEmpty;
    });
  }

  // NEW: Handle area selection
  void _onAreaSelected(String selectedArea) {
    // Extract area name (remove district suffix if present)
    String areaName = selectedArea;
    if (selectedArea.contains('(')) {
      areaName = selectedArea.split('(')[0].trim();
    }
    if (selectedArea.contains(',')) {
      areaName = selectedArea.split(',')[0].trim();
    }
    if (selectedArea.contains('(District)')) {
      areaName = selectedArea.replaceAll(' (District)', '').trim();
    }

    setState(() {
      _selectedSearchArea = areaName;
      _searchController.text = selectedArea;
      _showSuggestions = false;
      _selectedMainTab = 2; // Switch to search results mode
    });

    _searchFocusNode.unfocus();
  }

  // NEW: Clear search
  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _selectedSearchArea = null;
      _searchSuggestions = [];
      _showSuggestions = false;
      _selectedMainTab = 0; // Back to My Area
    });
  }

  Future<void> _loadPoliceStation() async {
    final userId = Provider.of<AuthService>(context, listen: false).currentUser?.uid;
    if (userId == null) return;

    try {
      final response = await _supabase
          .from('police_users')
          .select('station')
          .eq('uid', userId)
          .single();

      if (mounted) {
        setState(() {
          _policeStation = response['station'] as String?;
        });
        _loadReports();
        _startRealtimeSubscription();
      }
    } catch (e) {
      debugPrint('Error loading police station: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _startRealtimeSubscription() {
    _reportsSubscription = _supabase
        .from('reports')
        .stream(primaryKey: ['id'])
        .listen((List<Map<String, dynamic>> reports) {
      if (mounted) {
        _updateReportsList(reports);
      }
    }, onError: (error) {
      debugPrint('Realtime subscription error: $error');
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) _startRealtimeSubscription();
      });
    });
  }

  double _calculatePriorityScore(Map<String, dynamic> report) {
    final now = DateTime.now();
    final createdAt = (report['created_at'] as String?)?.isNotEmpty == true
        ? DateTime.parse(report['created_at'])
        : now;
    final age = now.difference(createdAt);

    final votes = (report['votes'] as Map<String, dynamic>?) ??
        {'fake': 0, 'normal': 0, 'dangerous': 0, 'suspicious': 0};
    final riskScore = (report['risk_score'] as num?)?.toDouble() ?? 0.0;
    final predictedLabel = report['predicted_label'] as String?;
    final predictedConfidence = (report['predicted_confidence'] as num?)?.toDouble() ?? 0.0;
    final isEmergency = report['is_emergency'] as bool? ?? false;
    final isSensitive = report['is_sensitive'] as bool? ?? false;
    final imageVerified = report['image_verified'] as bool? ?? false;

    double baseScore = riskScore * 0.5;

    int dangerous = votes['dangerous'] as int? ?? 0;
    int suspicious = votes['suspicious'] as int? ?? 0;
    int normal = votes['normal'] as int? ?? 0;
    int fake = votes['fake'] as int? ?? 0;
    int totalVotes = dangerous + suspicious + normal + fake;

    double voteScore = 0;
    if (totalVotes > 0) {
      double voteValue = ((dangerous * 1.0) + (suspicious * 0.5) + (normal * 0.2) + (fake * -1.0)) / totalVotes;
      voteScore = (voteValue * 50 + 50) * 0.3;
    }

    double bonusScore = 0;
    if (imageVerified) bonusScore += 10;
    if (predictedConfidence > 0.8) bonusScore += 5;
    if (isSensitive) bonusScore += 5;
    if (predictedLabel == 'dangerous') bonusScore += 10;
    bonusScore *= 0.2;

    double timeMultiplier;
    if (age.inHours < 6) {
      timeMultiplier = 1.0;
    } else if (age.inHours < 12) {
      timeMultiplier = 0.8;
    } else if (age.inHours < 24) {
      timeMultiplier = 0.5;
    } else if (age.inHours < 36 && (riskScore > 60 || isEmergency || isSensitive || predictedLabel == 'dangerous')) {
      timeMultiplier = 0.3;
    } else {
      timeMultiplier = 0.1;
    }

    if (isEmergency && age.inHours < 12) {
      timeMultiplier = 1.0;
    }

    return (baseScore + voteScore + bonusScore) * timeMultiplier;
  }

  void _updateReportsList(List<Map<String, dynamic>> newReports) {
    final reportsWithScores = newReports.map((report) {
      final score = _calculatePriorityScore(report);
      return {...report, '_priorityScore': score};
    }).toList();

    reportsWithScores.sort((a, b) =>
        (b['_priorityScore'] as double).compareTo(a['_priorityScore'] as double));

    setState(() {
      _reports = reportsWithScores;
      _isLoading = false;

      for (var report in _reports) {
        final id = report['id'].toString();
        if (!_sensitiveContentRevealed.containsKey(id)) {
          _sensitiveContentRevealed[id] = false;
        }
      }
    });
  }

  Future<void> _loadReports() async {
    try {
      final response = await _supabase
          .from('reports')
          .select('*')
          .limit(100);

      if (!mounted) return;
      _updateReportsList(List<Map<String, dynamic>>.from(response ?? []));
    } catch (e) {
      debugPrint('Error loading reports: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> _getFilteredReports() {
    List<Map<String, dynamic>> areaFiltered = _reports;

    // Existing: My Area filter
    if (_selectedMainTab == 0 && _policeStation != null) {
      areaFiltered = _reports.where((report) {
        final city = (report['city'] as String?)?.toLowerCase() ?? '';
        final station = _policeStation!.toLowerCase();
        return city.contains(station) || station.contains(city);
      }).toList();
    }

    // NEW: Search Area filter (tab 2)
    if (_selectedMainTab == 2 && _selectedSearchArea != null) {
      final searchLower = _selectedSearchArea!.toLowerCase();
      areaFiltered = _reports.where((report) {
        final city = (report['city'] as String?)?.toLowerCase() ?? '';
        final area = (report['area'] as String?)?.toLowerCase() ?? '';
        final location = (report['location'] as String?)?.toLowerCase() ?? '';

        return city.contains(searchLower) ||
            area.contains(searchLower) ||
            location.contains(searchLower);
      }).toList();
    }

    List<Map<String, dynamic>> categoryFiltered = areaFiltered;
    if (_selectedCategory > 0) {
      final selectedName = _offlineCategories[_selectedCategory]['name'].toString().toLowerCase();
      categoryFiltered = areaFiltered.where((report) {
        final crimeType = (report['crime_type'] as String? ?? '').toLowerCase();
        return crimeType.contains(selectedName);
      }).toList();
    }

    if (_sortMode == 'time') {
      categoryFiltered.sort((a, b) {
        final aTime = DateTime.parse(a['created_at'] as String);
        final bTime = DateTime.parse(b['created_at'] as String);
        return bTime.compareTo(aTime);
      });
    }

    return categoryFiltered;
  }

  bool _isOfflineCrime(String crimeType) {
    final onlineCrimes = ['hacking', 'harassment', 'fraud', 'scams', 'phishing',
      'cyberbullying', 'identity theft', 'online'];
    for (var onlineCrime in onlineCrimes) {
      if (crimeType.contains(onlineCrime)) return false;
    }
    return true;
  }

  bool _isSensitiveCrime(String crimeType) {
    final lowerType = crimeType.toLowerCase();
    final sensitiveKeywords = ['killing', 'murder', 'homicide', 'dead', 'body', 'corpse'];
    return sensitiveKeywords.any((keyword) => lowerType.contains(keyword));
  }

  void _handleSensitiveContentTap(String reportId, String crimeType) {
    if (_isSensitiveCrime(crimeType) && !_sensitiveContentRevealed[reportId]!) {
      _showSensitiveContentDialog(reportId, crimeType);
    }
  }

  void _showSensitiveContentDialog(String reportId, String crimeType) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.red, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 60),
              const SizedBox(height: 15),
              const Text(
                "⚠️ SENSITIVE CONTENT WARNING",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                crimeType.toUpperCase(),
                style: const TextStyle(
                  color: Colors.yellowAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 15),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  "This image may contain graphic violence or disturbing content.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    ),
                    child: const Text("CANCEL", style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      setState(() {
                        _sensitiveContentRevealed[reportId] = true;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text("VIEW ANYWAY", style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _takeInvestigation(String reportId) async {
    final userId = Provider.of<AuthService>(context, listen: false).currentUser?.uid;
    if (userId == null) return;

    try {
      final existing = await _supabase
          .from('investigations')
          .select()
          .eq('report_id', reportId)
          .maybeSingle();

      if (existing != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This report is already under investigation')),
        );
        return;
      }

      await _supabase.from('investigations').insert({
        'report_id': reportId,
        'officer_id': userId,
        'status': 'pending',
        'started_at': DateTime.now().toIso8601String(),
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report taken under investigation'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to take investigation: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Color _getCardColor(Map<String, dynamic> report) {
    final votes = (report['votes'] as Map<String, dynamic>?) ??
        {'fake': 0, 'normal': 0, 'dangerous': 0, 'suspicious': 0};

    final dangerousVotes = votes['dangerous'] as int? ?? 0;
    final suspiciousVotes = votes['suspicious'] as int? ?? 0;
    final fakeVotes = votes['fake'] as int? ?? 0;
    final normalVotes = votes['normal'] as int? ?? 0;
    final totalVotes = dangerousVotes + suspiciousVotes + fakeVotes + normalVotes;
    final aiLabel = report['predicted_label'] as String?;

    if (totalVotes == 0) {
      switch (aiLabel) {
        case 'dangerous': return Colors.red[800]!;
        case 'suspicious': return Colors.orange[800]!;
        case 'fake': return Colors.purple[700]!;
        case 'normal': return Colors.green[800]!;
        default:
          double riskScore = (report['risk_score'] as num?)?.toDouble() ?? 0.0;
          if (riskScore > 70) return Colors.red[900]!;
          if (riskScore > 50) return Colors.red[700]!;
          if (riskScore > 30) return Colors.orange[700]!;
          return Colors.grey[800]!;
      }
    }

    if (totalVotes < 2) {
      if (dangerousVotes == 1) return Colors.red[300]!;
      if (suspiciousVotes == 1) return Colors.orange[300]!;
      if (fakeVotes == 1) return Colors.purple[300]!;
      if (normalVotes == 1) return Colors.green[300]!;
      return Colors.grey[700]!;
    }

    if (fakeVotes >= 3) {
      final fakePercent = (fakeVotes / totalVotes) * 100;
      if (fakePercent >= 70) return Colors.purple[900]!;
      if (fakePercent >= 50) return Colors.purple[700]!;
      return Colors.purple[500]!;
    }

    if (dangerousVotes >= 3) {
      final dangerPercent = (dangerousVotes / totalVotes) * 100;
      if (dangerPercent >= 80) return Colors.red[900]!;
      if (dangerPercent >= 60) return Colors.red[700]!;
      return Colors.red[500]!;
    }

    if (dangerousVotes == 2) {
      if (totalVotes <= 4) return Colors.orange[700]!;
      return Colors.orange[500]!;
    }

    if (dangerousVotes == 1) {
      if (totalVotes <= 3) return Colors.yellow[700]!;
      return Colors.yellow[500]!;
    }

    if (suspiciousVotes >= 3) {
      final suspiciousPercent = (suspiciousVotes / totalVotes) * 100;
      if (suspiciousPercent >= 70) return Colors.orange[900]!;
      return Colors.orange[700]!;
    }

    if (suspiciousVotes == 2) return Colors.amber[700]!;
    if (suspiciousVotes == 1) return Colors.amber[300]!;

    if (normalVotes >= 3) {
      final normalPercent = (normalVotes / totalVotes) * 100;
      if (normalPercent >= 80) return Colors.green[900]!;
      if (normalPercent >= 60) return Colors.green[700]!;
      return Colors.green[500]!;
    }

    if (normalVotes == 2) return Colors.lightGreen[700]!;
    if (normalVotes == 1) return Colors.lightGreen[300]!;

    final maxVotes = [dangerousVotes, suspiciousVotes, fakeVotes, normalVotes].reduce(math.max);
    final voteTypesWithVotes = [
      dangerousVotes > 0,
      suspiciousVotes > 0,
      fakeVotes > 0,
      normalVotes > 0
    ].where((hasVotes) => hasVotes).length;

    if (voteTypesWithVotes >= 2) {
      if (dangerousVotes > 0 && dangerousVotes == maxVotes) return Colors.deepOrange[700]!;
      if (suspiciousVotes > 0 && suspiciousVotes == maxVotes) return Colors.amber[800]!;
      return Colors.blueGrey[700]!;
    }

    return Colors.grey[700]!;
  }

  String _formatDate(String dateString) {
    final date = DateTime.parse(dateString);
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    if (difference.inDays < 7) return '${difference.inDays}d ago';
    return DateFormat('MMM dd, yyyy').format(date);
  }

  List<double>? _parseCoordinates(String? location) {
    if (location == null || !location.startsWith('POINT(')) return null;
    final coordsStr = location.replaceAll('POINT(', '').replaceAll(')', '').trim();
    final coords = coordsStr.split(' ').map((s) => double.tryParse(s)).whereType<double>().toList();
    return coords.length == 2 ? coords : null;
  }

  String _getLocationText(Map<String, dynamic> report) {
    final crimeType = (report['crime_type'] as String? ?? '').toLowerCase();
    if (!_isOfflineCrime(crimeType)) return 'Online Incident';

    final coords = _parseCoordinates(report['location'] as String?);
    if (coords != null) {
      return 'Area: ${coords[1].toStringAsFixed(5)}, ${coords[0].toStringAsFixed(5)}';
    }

    final city = report['city'] as String?;
    if (city != null && city.isNotEmpty) return 'Area: $city';

    return 'Location: Not Specified';
  }

  // NEW: Updated to include Search Area tab
  Widget _buildAreaToggle() {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: Colors.grey[900],
        border: Border(
          bottom: BorderSide(color: Colors.grey[800]!, width: 1),
        ),
      ),
      child: Row(
        children: [
          _buildAreaTab('MY AREA', 0, Icons.location_on, Colors.blue),
          _buildAreaTab('ALL BANGLADESH', 1, Icons.map, Colors.green),
          _buildAreaTab('SEARCH', 2, Icons.search, Colors.orange), // NEW
        ],
      ),
    );
  }

  Widget _buildAreaTab(String label, int index, IconData icon, Color activeColor) {
    final isSelected = _selectedMainTab == index;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedMainTab = index;
            if (index != 2) {
              // Clear search when switching away from search tab
              _showSuggestions = false;
            }
          });
        },
        child: Container(
          decoration: BoxDecoration(
            color: isSelected ? activeColor.withOpacity(0.2) : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: isSelected ? activeColor : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: isSelected ? activeColor : Colors.grey[600],
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey[600],
                  fontWeight: FontWeight.bold,
                  fontSize: 12, // Slightly smaller to fit 3 tabs
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // NEW: Search bar widget - FIXED OVERFLOW
  Widget _buildSearchBar() {
    if (_selectedMainTab != 2) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        border: Border(
          bottom: BorderSide(color: Colors.grey[800]!, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min, // FIXED: Prevent overflow
        children: [
          TextField(
            controller: _searchController,
            focusNode: _searchFocusNode,
            onChanged: _onSearchChanged,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search area (e.g., Mirpur, মিরপুর)...',
              hintStyle: TextStyle(color: Colors.grey[500]),
              prefixIcon: Icon(Icons.search, color: Colors.grey[500]),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                icon: Icon(Icons.clear, color: Colors.grey[500]),
                onPressed: _clearSearch,
              )
                  : null,
              filled: true,
              fillColor: Colors.grey[800],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          if (_selectedSearchArea != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green[400], size: 16),
                  const SizedBox(width: 8),
                  Expanded( // FIXED: Prevent text overflow
                    child: Text(
                      'Showing results for: $_selectedSearchArea',
                      style: TextStyle(
                        color: Colors.green[400],
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _clearSearch,
                    child: const Text('Clear', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // NEW: Search suggestions dropdown - FIXED OVERFLOW WITH EXPANDED
  Widget _buildSearchSuggestions() {
    if (!_showSuggestions || _searchSuggestions.isEmpty) return const SizedBox.shrink();

    // FIXED: Wrap in Expanded to prevent overflow, or use constrained container
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      constraints: const BoxConstraints(maxHeight: 200), // FIXED: Limit height
      decoration: BoxDecoration(
        color: Colors.grey[800],
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect( // FIXED: Clip content to rounded corners
        borderRadius: BorderRadius.circular(12),
        child: ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: _searchSuggestions.length,
          itemBuilder: (context, index) {
            final suggestion = _searchSuggestions[index];
            return ListTile(
              dense: true,
              leading: Icon(
                suggestion.contains('(District)') ? Icons.location_city : Icons.location_on,
                color: Colors.orange,
                size: 20,
              ),
              title: Text(
                suggestion,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                overflow: TextOverflow.ellipsis, // FIXED: Prevent text overflow
              ),
              onTap: () => _onAreaSelected(suggestion),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        border: Border(
          bottom: BorderSide(color: Colors.grey[800]!, width: 1),
        ),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _offlineCategories.length,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemBuilder: (context, index) {
          final category = _offlineCategories[index];
          final isSelected = _selectedCategory == index;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(category['icon'] as IconData, size: 14,
                      color: isSelected ? Colors.white : category['color'] as Color),
                  const SizedBox(width: 4),
                  Text(
                    category['name'] as String,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.grey[400],
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              selected: isSelected,
              onSelected: (selected) => setState(() => _selectedCategory = selected ? index : 0),
              selectedColor: category['color'] as Color,
              checkmarkColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected ? (category['color'] as Color) : (category['color'] as Color).withOpacity(0.3),
                  width: 1,
                ),
              ),
              backgroundColor: Colors.grey[800],
              padding: const EdgeInsets.symmetric(horizontal: 10),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          );
        },
      ),
    );
  }

  Widget _buildSortToggle() {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.grey[900],
        border: Border(
          bottom: BorderSide(color: Colors.grey[800]!, width: 1),
        ),
      ),
      child: Row(
        children: [
          Text('Sort:', style: TextStyle(color: Colors.grey[500], fontSize: 12)),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                _buildSortChip('Priority', 'priority', Icons.trending_up, Colors.redAccent),
                const SizedBox(width: 8),
                _buildSortChip('Time', 'time', Icons.access_time, Colors.blueAccent),
              ],
            ),
          ),
          Text(
            '${_getFilteredReports().length} reports',
            style: TextStyle(color: Colors.grey[600], fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildSortChip(String label, String mode, IconData icon, Color activeColor) {
    final isSelected = _sortMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _sortMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? activeColor.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? activeColor : Colors.grey[700]!,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: isSelected ? activeColor : Colors.grey[500]),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? activeColor : Colors.grey[500],
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview({
    required List<dynamic> images,
    required String reportId,
    required String crimeType,
  }) {
    if (images.isEmpty) return const SizedBox();
    final imageUrl = images[0] as String;
    final isSensitive = _isSensitiveCrime(crimeType) && !_sensitiveContentRevealed[reportId]!;

    return GestureDetector(
      onTap: () => _handleSensitiveContentTap(reportId, crimeType),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (context, url) => AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(color: Colors.grey[800],
                    child: const Center(child: CircularProgressIndicator())),
              ),
              errorWidget: (context, url, error) => AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(color: Colors.grey[800],
                    child: Icon(Icons.broken_image, color: Colors.grey[600], size: 48)),
              ),
            ),
          ),
          if (isSensitive)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.black.withOpacity(0.6),
                  border: Border.all(color: Colors.redAccent, width: 2),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.yellowAccent, size: 48),
                      const SizedBox(height: 12),
                      const Text('SENSITIVE CONTENT',
                          style: TextStyle(color: Colors.white, fontSize: 20,
                              fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                      const SizedBox(height: 8),
                      Text(crimeType.toUpperCase(),
                          style: const TextStyle(color: Colors.yellowAccent,
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      const Text('Tap to view', style: TextStyle(color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
          if (_sensitiveContentRevealed[reportId]! && _isSensitiveCrime(crimeType))
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Colors.red, Colors.redAccent]),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: Colors.red.withOpacity(0.5), blurRadius: 8, spreadRadius: 2)],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text('SENSITIVE', style: TextStyle(color: Colors.white, fontSize: 12,
                        fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReportCard(Map<String, dynamic> report, int index) {
    final reportId = report['id'].toString();
    final reportText = report['description'] ?? 'No description provided';
    final crimeType = report['crime_type'] as String? ?? 'Unknown';
    final locationText = _getLocationText(report);
    final images = (report['images'] as List<dynamic>?) ?? [];
    final audioUrl = report['audio_url'] as String?;
    final timestamp = report['created_at'] as String? ?? DateTime.now().toString();
    final votes = (report['votes'] as Map<String, dynamic>?) ??
        {'fake': 0.0, 'normal': 0.0, 'dangerous': 0.0, 'suspicious': 0.0};
    final isEmergency = report['is_emergency'] as bool? ?? false;
    final cardColor = _getCardColor(report);
    final isDarkBackground = cardColor.computeLuminance() < 0.3;
    final textColor = isDarkBackground ? Colors.white : Colors.black87;
    final priorityScore = report['_priorityScore'] as double? ?? 0.0;

    return AnimationConfiguration.staggeredList(
      position: index,
      duration: const Duration(milliseconds: 500),
      child: SlideAnimation(
        verticalOffset: 30.0,
        child: FadeInAnimation(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: GestureDetector(
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    backgroundColor: const Color(0xFF1E1E1E),
                    title: const Text('Take Investigation?', style: TextStyle(color: Colors.white)),
                    content: const Text(
                      'Do you want to take this report under investigation?',
                      style: TextStyle(color: Colors.white70),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                        onPressed: () {
                          Navigator.pop(context);
                          _takeInvestigation(reportId);
                        },
                        child: const Text('Take Investigation'),
                      ),
                    ],
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [cardColor, _darkenColor(cardColor, 0.1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(color: cardColor.withOpacity(0.4), blurRadius: 8,
                        spreadRadius: 1, offset: const Offset(0, 4)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Material(
                    color: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.3),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(_isOfflineCrime(crimeType.toLowerCase()) ?
                                    Icons.location_on : Icons.wifi,
                                        size: 12, color: textColor.withOpacity(0.9)),
                                    const SizedBox(width: 4),
                                    Text(
                                      crimeType.toUpperCase(),
                                      style: TextStyle(color: textColor.withOpacity(0.9),
                                          fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (isEmergency)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.red.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.warning, size: 10, color: Colors.redAccent),
                                      SizedBox(width: 2),
                                      Text('SOS', style: TextStyle(color: Colors.redAccent,
                                          fontSize: 9, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                ),
                              if (priorityScore > 30) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: priorityScore > 50 ? Colors.red.withOpacity(0.2) :
                                    Colors.orange.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    priorityScore.toStringAsFixed(0),
                                    style: TextStyle(
                                      color: priorityScore > 50 ? Colors.redAccent : Colors.orangeAccent,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            reportText,
                            style: TextStyle(color: textColor, fontSize: 14,
                                fontWeight: FontWeight.w500, height: 1.3),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(Icons.location_on, size: 12, color: textColor.withOpacity(0.7)),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  locationText,
                                  style: TextStyle(color: textColor.withOpacity(0.7), fontSize: 11),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (images.isNotEmpty)
                            _buildImagePreview(images: images, reportId: reportId, crimeType: crimeType),
                          if (audioUrl != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Icon(Icons.audiotrack, color: textColor.withOpacity(0.7), size: 14),
                                  const SizedBox(width: 4),
                                  Text('Audio available',
                                      style: TextStyle(color: textColor.withOpacity(0.7), fontSize: 11)),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDate(timestamp),
                                  style: TextStyle(color: textColor.withOpacity(0.5), fontSize: 10),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      'Tap to investigate',
                                      style: TextStyle(
                                        color: textColor.withOpacity(0.5),
                                        fontSize: 10,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.touch_app, color: textColor.withOpacity(0.5), size: 12),
                                  ],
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
            ),
          ),
        ),
      ),
    );
  }

  Color _darkenColor(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    final darkened = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));
    return darkened.toColor();
  }

  Widget _buildShimmerLoading() {
    return Shimmer.fromColors(
      baseColor: Colors.grey[800]!,
      highlightColor: Colors.grey[700]!,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: 3,
        itemBuilder: (context, index) {
          return Card(
            color: Colors.grey[850],
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: const SizedBox(height: 200, width: double.infinity),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    String message = 'No reports found';
    String subMessage = '';

    if (_selectedMainTab == 0) {
      subMessage = 'No reports in your area';
    } else if (_selectedMainTab == 1) {
      subMessage = 'No reports in Bangladesh';
    } else if (_selectedMainTab == 2) {
      if (_selectedSearchArea == null) {
        message = 'Search for an area';
        subMessage = 'Type area name in Bangla or English';
      } else {
        subMessage = 'No reports found in $_selectedSearchArea';
      }
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
              _selectedMainTab == 2 && _selectedSearchArea == null
                  ? Icons.search
                  : Icons.assignment,
              size: 64,
              color: Colors.grey[600]
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(color: Colors.grey, fontSize: 18, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Text(
            subMessage,
            style: const TextStyle(color: Colors.grey, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        return Opacity(
          opacity: _fadeAnimation.value,
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              title: const Text(
                'COMMUNITY REPORTS',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1),
              ),
              centerTitle: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
              flexibleSpace: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.blue[900]!, Colors.black],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: () {
                    setState(() => _isLoading = true);
                    _loadReports();
                  },
                  tooltip: 'Refresh',
                  color: Colors.white70,
                ),
              ],
            ),
            body: Column(
              children: [
                _buildAreaToggle(),
                // NEW: Search bar (only shows when Search tab selected)
                _buildSearchBar(),
                // NEW: Search suggestions dropdown - FIXED
                if (_showSuggestions && _selectedMainTab == 2)
                  _buildSearchSuggestions(),
                _buildCategoryChips(),
                _buildSortToggle(),
                Expanded(
                  child: Stack(
                    children: [
                      if (_isLoading) _buildShimmerLoading(),
                      if (!_isLoading && _getFilteredReports().isEmpty) _buildEmptyState(),
                      if (!_isLoading && _getFilteredReports().isNotEmpty)
                        RefreshIndicator(
                          onRefresh: _loadReports,
                          color: Colors.blue,
                          backgroundColor: Colors.grey[900],
                          child: AnimationLimiter(
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: _getFilteredReports().length,
                              itemBuilder: (context, index) {
                                final report = _getFilteredReports()[index];
                                return _buildReportCard(report, index);
                              },
                            ),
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
    );
  }
}