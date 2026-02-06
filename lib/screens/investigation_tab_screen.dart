// screens/investigation_tab_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:intl/intl.dart';

import '../services/auth_service.dart';

class InvestigationTabScreen extends StatefulWidget {
  const InvestigationTabScreen({super.key});

  @override
  State<InvestigationTabScreen> createState() => _InvestigationTabScreenState();
}

class _InvestigationTabScreenState extends State<InvestigationTabScreen>
    with TickerProviderStateMixin {
  final SupabaseClient _supabase = Supabase.instance.client;

  List<Map<String, dynamic>> _investigations = [];
  bool _isLoading = true;
  int _selectedFilter = 0; // 0: All, 1: Pending, 2: In Progress, 3: Under Review, 4: Completed/Closed

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  final ScrollController _scrollController = ScrollController();

  StreamSubscription<List<Map<String, dynamic>>>? _investigationsSubscription;

  // Timer for live UI updates every minute
  Timer? _liveUpdateTimer;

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
    _loadInvestigations();
    _startRealtimeSubscription();
    _animationController.forward();

    // Start live timer for updating time displays every minute
    _liveUpdateTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _liveUpdateTimer?.cancel();
    _animationController.dispose();
    _scrollController.dispose();
    _investigationsSubscription?.cancel();
    super.dispose();
  }

  void _startRealtimeSubscription() {
    final userId = Provider.of<AuthService>(context, listen: false).currentUser?.uid;
    if (userId == null) return;

    _investigationsSubscription = _supabase
        .from('investigations')
        .stream(primaryKey: ['id'])
        .eq('officer_id', userId)
        .listen((investigations) {
      if (mounted) {
        _updateInvestigationsList(investigations);
      }
    }, onError: (error) {
      debugPrint('Investigations subscription error: $error');
    });
  }

  void _updateInvestigationsList(List<Map<String, dynamic>> investigations) {
    setState(() {
      _investigations = investigations;
      _isLoading = false;
    });
  }

  Future<void> _loadInvestigations() async {
    try {
      final userId = Provider.of<AuthService>(context, listen: false).currentUser?.uid;
      if (userId == null) return;

      final response = await _supabase
          .from('investigations')
          .select('*, reports(*)')
          .eq('officer_id', userId)
          .order('started_at', ascending: false);

      if (!mounted) return;

      setState(() {
        _investigations = List<Map<String, dynamic>>.from(response ?? []);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      debugPrint('Error loading investigations: $e');
    }
  }

  // Calculate displayed investigation time
  // Shows time from started_at until now (for active) or completed_at (for finished)
  String _getDisplayedTime(Map<String, dynamic> investigation) {
    final startedAt = DateTime.parse(investigation['started_at'] as String);
    final status = investigation['status'] as String? ?? 'pending';
    final completedAt = investigation['completed_at'] != null
        ? DateTime.parse(investigation['completed_at'] as String)
        : null;
    final now = DateTime.now();

    // If completed/closed, show final duration
    if (status == 'completed' || status == 'closed') {
      if (completedAt != null) {
        return _formatDuration(completedAt.difference(startedAt));
      }
      // Fallback to updated_at if completed_at not set
      final updatedAt = DateTime.parse(investigation['updated_at'] as String);
      return _formatDuration(updatedAt.difference(startedAt));
    }

    // Active case - show live duration from started_at to now
    return _formatDuration(now.difference(startedAt));
  }

  // Check if investigation is currently active (not completed/closed)
  bool _isActiveInvestigation(String status) {
    return status != 'completed' && status != 'closed';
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

  String _formatDuration(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;

    final List<String> parts = [];
    if (days > 0) parts.add('${days}d');
    if (hours > 0) parts.add('${hours}h');
    if (minutes > 0) parts.add('${minutes}m');

    return parts.isEmpty ? '0m' : parts.join(' ');
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending': return Colors.blue[700]!;
      case 'in_progress': return Colors.orange[700]!;
      case 'under_review': return Colors.purple[700]!;
      case 'completed': return Colors.green[700]!;
      case 'closed': return Colors.grey[700]!;
      default: return Colors.grey[700]!;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending': return Icons.access_time;
      case 'in_progress': return Icons.play_circle;
      case 'under_review': return Icons.rate_review;
      case 'completed': return Icons.check_circle;
      case 'closed': return Icons.lock;
      default: return Icons.help;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending': return 'Pending';
      case 'in_progress': return 'In Progress';
      case 'under_review': return 'Under Review';
      case 'completed': return 'Completed';
      case 'closed': return 'Closed';
      default: return 'Unknown';
    }
  }

  // Get available next statuses based on current status
  List<String> _getNextStatuses(String currentStatus) {
    switch (currentStatus) {
      case 'pending':
        return ['in_progress'];
      case 'in_progress':
        return ['under_review', 'completed'];
      case 'under_review':
        return ['completed', 'in_progress'];
      case 'completed':
        return ['closed'];
      case 'closed':
        return []; // Terminal state
      default:
        return [];
    }
  }

  Future<void> _updateStatus(String investigationId, String newStatus, {String? reason}) async {
    try {
      // Get current status for history
      final current = await _supabase
          .from('investigations')
          .select('status, status_history')
          .eq('id', investigationId)
          .single();

      final currentStatus = current['status'] as String;
      final history = List<Map<String, dynamic>>.from(current['status_history'] as List? ?? []);

      // Build history entry
      final historyEntry = {
        'from_status': currentStatus,
        'to_status': newStatus,
        'changed_at': DateTime.now().toIso8601String(),
        'reason': reason,
      };

      // Build update data
      final updateData = {
        'status': newStatus,
        'updated_at': DateTime.now().toIso8601String(),
        'status_history': [...history, historyEntry],
      };

      // If completing/closing, auto-stop tracking by setting completed_at
      if (newStatus == 'completed' || newStatus == 'closed') {
        updateData['completed_at'] = DateTime.now().toIso8601String();
        updateData['is_active'] = false;
      }

      await _supabase.from('investigations').update(updateData).eq('id', investigationId);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status updated to ${_getStatusText(newStatus)}'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update status: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _addNote(String investigationId, String note) async {
    try {
      final current = await _supabase
          .from('investigations')
          .select('notes')
          .eq('id', investigationId)
          .single();

      final existingNotes = current['notes'] as String? ?? '';
      final timestamp = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
      final newNote = existingNotes.isEmpty
          ? '[$timestamp] $note'
          : '$existingNotes\n\n[$timestamp] $note';

      await _supabase.from('investigations').update({
        'notes': newNote,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', investigationId);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Note added successfully'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to add note: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _addObservation(String investigationId, String observation) async {
    try {
      final current = await _supabase
          .from('investigations')
          .select('observations')
          .eq('id', investigationId)
          .single();

      final existingObs = current['observations'] as String? ?? '';
      final timestamp = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
      final newObs = existingObs.isEmpty
          ? '[$timestamp] $observation'
          : '$existingObs\n\n[$timestamp] $observation';

      await _supabase.from('investigations').update({
        'observations': newObs,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', investigationId);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Observation recorded'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to add observation: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showStatusUpdateDialog(String investigationId, String currentStatus) {
    final nextStatuses = _getNextStatuses(currentStatus);
    final reasonController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[700],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'UPDATE CASE STATUS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Current: ${_getStatusText(currentStatus)}',
                style: TextStyle(color: _getStatusColor(currentStatus), fontSize: 14),
              ),
              const SizedBox(height: 20),

              // Warning for final status
              if (nextStatuses.contains('completed') || nextStatuses.contains('closed'))
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.withOpacity(0.5)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.warning_amber, color: Colors.orange),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'This will stop the time tracker and mark the case as resolved.',
                          style: TextStyle(color: Colors.orange, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),

              // Reason input
              TextField(
                controller: reasonController,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Add reason for status change (optional)...',
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  filled: true,
                  fillColor: Colors.grey[850],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
              const SizedBox(height: 20),

              const Text(
                'Select new status:',
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(height: 12),

              if (nextStatuses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[850],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock, color: Colors.grey),
                      SizedBox(width: 12),
                      Text(
                        'No further status changes available',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              else
                ...nextStatuses.map((status) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(_getStatusIcon(status), color: _getStatusColor(status)),
                    title: Text(
                      _getStatusText(status),
                      style: TextStyle(
                        color: _getStatusColor(status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    tileColor: _getStatusColor(status).withOpacity(0.1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: _getStatusColor(status).withOpacity(0.3)),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      _updateStatus(investigationId, status, reason: reasonController.text.trim());
                    },
                  ),
                )),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddNoteDialog(String investigationId, {bool isObservation = false}) {
    final controller = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[700],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                isObservation ? 'ADD OBSERVATION' : 'ADD CASE NOTE',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: controller,
                maxLines: 5,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: isObservation
                      ? 'Enter your observation...'
                      : 'Enter your note...',
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  filled: true,
                  fillColor: Colors.grey[850],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    if (controller.text.trim().isNotEmpty) {
                      Navigator.pop(context);
                      if (isObservation) {
                        _addObservation(investigationId, controller.text.trim());
                      } else {
                        _addNote(investigationId, controller.text.trim());
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isObservation ? Colors.purple : Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(isObservation ? 'SAVE OBSERVATION' : 'SAVE NOTE'),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _showNotesDialog(Map<String, dynamic> investigation) {
    final notes = investigation['notes'] as String? ?? 'No notes added yet.';
    final observations = investigation['observations'] as String? ?? 'No observations recorded yet.';
    final history = List<Map<String, dynamic>>.from(investigation['status_history'] as List? ?? []);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: DefaultTabController(
            length: 3,
            child: Column(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[700],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const TabBar(
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: Colors.blue,
                  tabs: [
                    Tab(text: 'Notes'),
                    Tab(text: 'Observations'),
                    Tab(text: 'History'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      // Notes Tab
                      SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          notes,
                          style: const TextStyle(
                            color: Colors.white70,
                            height: 1.6,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      // Observations Tab
                      SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          observations,
                          style: const TextStyle(
                            color: Colors.white70,
                            height: 1.6,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      // History Tab
                      ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: history.length,
                        reverse: true, // Show newest first
                        itemBuilder: (context, index) {
                          final entry = history.reversed.toList()[index];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey[850],
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[800]!),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getStatusColor(entry['from_status']).withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _getStatusText(entry['from_status']),
                                        style: TextStyle(
                                          color: _getStatusColor(entry['from_status']),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 8),
                                      child: Icon(Icons.arrow_forward, color: Colors.grey, size: 16),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getStatusColor(entry['to_status']).withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _getStatusText(entry['to_status']),
                                        style: TextStyle(
                                          color: _getStatusColor(entry['to_status']),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (entry['reason'] != null && entry['reason'].toString().isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Reason: ${entry['reason']}',
                                    style: TextStyle(color: Colors.grey[500], fontSize: 12),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  DateFormat('MMM dd, yyyy - HH:mm').format(
                                    DateTime.parse(entry['changed_at']),
                                  ),
                                  style: TextStyle(color: Colors.grey[600], fontSize: 11),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _getFilteredInvestigations() {
    switch (_selectedFilter) {
      case 1: // Pending
        return _investigations.where((inv) => inv['status'] == 'pending').toList();
      case 2: // In Progress
        return _investigations.where((inv) => inv['status'] == 'in_progress').toList();
      case 3: // Under Review
        return _investigations.where((inv) => inv['status'] == 'under_review').toList();
      case 4: // Completed/Closed
        return _investigations.where((inv) =>
        inv['status'] == 'completed' || inv['status'] == 'closed').toList();
      default: // All
        return _investigations;
    }
  }

  Widget _buildFilterChips() {
    final filters = [
      {'label': 'All', 'icon': Icons.all_inclusive, 'color': Colors.white},
      {'label': 'Pending', 'icon': Icons.access_time, 'color': Colors.blue},
      {'label': 'In Progress', 'icon': Icons.play_circle, 'color': Colors.orange},
      {'label': 'Under Review', 'icon': Icons.rate_review, 'color': Colors.purple},
      {'label': 'Done', 'icon': Icons.check_circle, 'color': Colors.green},
    ];

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedFilter == index;
          return FilterChip(
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(filter['icon'] as IconData, size: 16,
                    color: isSelected ? Colors.white : filter['color'] as Color),
                const SizedBox(width: 6),
                Text(
                  filter['label'] as String,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.grey[400],
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            selected: isSelected,
            onSelected: (selected) => setState(() => _selectedFilter = selected ? index : 0),
            selectedColor: filter['color'] as Color,
            checkmarkColor: Colors.white,
            backgroundColor: Colors.grey[850],
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isSelected ? (filter['color'] as Color) : Colors.grey[700]!,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvestigationCard(Map<String, dynamic> investigation, int index) {
    final report = investigation['reports'] as Map<String, dynamic>? ?? {};
    final investigationId = investigation['id'].toString();
    final status = investigation['status'] as String? ?? 'pending';
    final startedAt = investigation['started_at'] as String? ?? DateTime.now().toString();
    final reportText = report['description'] ?? 'No description provided';
    final crimeType = report['crime_type'] as String? ?? 'Unknown';
    final images = (report['images'] as List<dynamic>?) ?? [];
    final city = report['city'] as String? ?? 'Unknown location';
    final isActive = _isActiveInvestigation(status);
    final hasNotes = (investigation['notes'] as String? ?? '').isNotEmpty;
    final hasObservations = (investigation['observations'] as String? ?? '').isNotEmpty;

    return AnimationConfiguration.staggeredList(
      position: index,
      duration: const Duration(milliseconds: 500),
      child: SlideAnimation(
        verticalOffset: 50.0,
        child: FadeInAnimation(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.grey[850]!, Colors.grey[900]!],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: _getStatusColor(status).withOpacity(0.2),
                    blurRadius: 15,
                    spreadRadius: 2,
                    offset: const Offset(0, 8),
                  ),
                ],
                border: isActive
                    ? Border.all(color: Colors.green.withOpacity(0.5), width: 1)
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header with status and time
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _getStatusColor(status).withOpacity(0.1),
                        border: Border(
                          bottom: BorderSide(color: _getStatusColor(status).withOpacity(0.2)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _getStatusColor(status),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_getStatusIcon(status), color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  _getStatusText(status).toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          // Time tracking display - shows investigation duration
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isActive ? Colors.green.withOpacity(0.2) : Colors.grey[800],
                              borderRadius: BorderRadius.circular(20),
                              border: isActive ? Border.all(color: Colors.green.withOpacity(0.5)) : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isActive ? Icons.timer : Icons.access_time,
                                  color: isActive ? Colors.green : Colors.grey[500],
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _getDisplayedTime(investigation),
                                  style: TextStyle(
                                    color: isActive ? Colors.green : Colors.grey[400],
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Case details
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.blue.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  crimeType.toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.blue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.location_on, size: 14, color: Colors.grey[500]),
                              const SizedBox(width: 4),
                              Text(
                                city,
                                style: TextStyle(color: Colors.grey[500], fontSize: 12),
                              ),
                              const Spacer(),
                              Text(
                                _formatDate(startedAt),
                                style: TextStyle(color: Colors.grey[600], fontSize: 11),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            reportText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              height: 1.4,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),

                          // Indicators for notes/observations
                          if (hasNotes || hasObservations)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  if (hasNotes)
                                    Container(
                                      margin: const EdgeInsets.only(right: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.note, size: 12, color: Colors.blue[400]),
                                          const SizedBox(width: 4),
                                          Text('Note', style: TextStyle(color: Colors.blue[400], fontSize: 10)),
                                        ],
                                      ),
                                    ),
                                  if (hasObservations)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.purple.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.visibility, size: 12, color: Colors.purple[400]),
                                          const SizedBox(width: 4),
                                          Text('Obs', style: TextStyle(color: Colors.purple[400], fontSize: 10)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),

                          if (images.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  images[0],
                                  height: 120,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Container(
                                      height: 120,
                                      color: Colors.grey[800],
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          value: loadingProgress.expectedTotalBytes != null
                                              ? loadingProgress.cumulativeBytesLoaded /
                                              loadingProgress.expectedTotalBytes!
                                              : null,
                                        ),
                                      ),
                                    );
                                  },
                                  errorBuilder: (context, error, stackTrace) => Container(
                                    height: 120,
                                    color: Colors.grey[800],
                                    child: Center(
                                      child: Icon(Icons.broken_image, color: Colors.grey[600], size: 32),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Action buttons
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.3),
                        border: Border(
                          top: BorderSide(color: Colors.grey[800]!),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Status info or closed indicator
                          Expanded(
                            child: isActive
                                ? Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Tracking Active',
                                  style: TextStyle(
                                    color: Colors.green,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            )
                                : Row(
                              children: [
                                Icon(Icons.lock, color: Colors.grey[500], size: 16),
                                const SizedBox(width: 8),
                                Text(
                                  'Case Closed • ${_getDisplayedTime(investigation)} total',
                                  style: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 8),

                          // Add note button
                          ElevatedButton.icon(
                            onPressed: () => _showAddNoteDialog(investigationId),
                            icon: const Icon(Icons.note_add, size: 16),
                            label: const Text('NOTE'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue[700],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),

                          const SizedBox(width: 8),

                          // More options button
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert, color: Colors.white),
                            color: Colors.grey[850],
                            onSelected: (value) {
                              switch (value) {
                                case 'observation':
                                  _showAddNoteDialog(investigationId, isObservation: true);
                                  break;
                                case 'status':
                                  _showStatusUpdateDialog(investigationId, status);
                                  break;
                                case 'view':
                                  _showNotesDialog(investigation);
                                  break;
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'view',
                                child: Row(
                                  children: [
                                    Icon(Icons.visibility, color: Colors.white, size: 20),
                                    SizedBox(width: 12),
                                    Text('View Details', style: TextStyle(color: Colors.white)),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'observation',
                                child: Row(
                                  children: [
                                    Icon(Icons.visibility, color: Colors.purple, size: 20),
                                    SizedBox(width: 12),
                                    Text('Add Observation', style: TextStyle(color: Colors.white)),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'status',
                                enabled: status != 'closed',
                                child: Row(
                                  children: [
                                    Icon(Icons.swap_horiz,
                                        color: status != 'closed' ? Colors.orange : Colors.grey,
                                        size: 20),
                                    const SizedBox(width: 12),
                                    Text(
                                      'Change Status',
                                      style: TextStyle(
                                        color: status != 'closed' ? Colors.white : Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
    );
  }

  Widget _buildShimmerLoading() {
    return Shimmer.fromColors(
      baseColor: Colors.grey[800]!,
      highlightColor: Colors.grey[700]!,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 5,
        itemBuilder: (context, index) {
          return Card(
            color: Colors.grey[850],
            margin: const EdgeInsets.only(bottom: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 8,
            child: const SizedBox(height: 280, width: double.infinity),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    final filterTexts = ['investigations', 'pending cases', 'in-progress cases', 'under review cases', 'completed cases'];
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.work_off, size: 80, color: Colors.grey[600]),
          const SizedBox(height: 20),
          Text(
            'No ${filterTexts[_selectedFilter]} found',
            style: TextStyle(color: Colors.grey[500], fontSize: 18, fontWeight: FontWeight.w500),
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
                'MY INVESTIGATIONS',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1),
              ),
              centerTitle: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
              flexibleSpace: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.orange[900]!, Colors.black],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              actions: [
                // Show count of active tracking cases
                StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _supabase
                      .from('investigations')
                      .stream(primaryKey: ['id'])
                      .eq('officer_id', Provider.of<AuthService>(context).currentUser?.uid ?? ''),
                  builder: (context, snapshot) {
                    final activeCount = (snapshot.data ?? [])
                        .where((inv) => _isActiveInvestigation(inv['status'] as String? ?? ''))
                        .length;

                    if (activeCount == 0) return const SizedBox.shrink();

                    return Container(
                      margin: const EdgeInsets.only(right: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.green),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.timer, color: Colors.green, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            '$activeCount ACTIVE',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            body: Column(
              children: [
                _buildFilterChips(),
                Expanded(
                  child: Stack(
                    children: [
                      if (_isLoading) _buildShimmerLoading(),
                      if (!_isLoading && _getFilteredInvestigations().isEmpty) _buildEmptyState(),
                      if (!_isLoading && _getFilteredInvestigations().isNotEmpty)
                        RefreshIndicator(
                          onRefresh: _loadInvestigations,
                          color: Colors.orange,
                          backgroundColor: Colors.grey[900],
                          child: AnimationLimiter(
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: _getFilteredInvestigations().length,
                              itemBuilder: (context, index) {
                                final investigation = _getFilteredInvestigations()[index];
                                return _buildInvestigationCard(investigation, index);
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