import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../model/crime_record.dart';
import '../../services/crime_data_api.dart';

class CrimeListScreen extends StatefulWidget {
  const CrimeListScreen({super.key});

  @override
  State<CrimeListScreen> createState() => _CrimeListScreenState();
}

class _CrimeListScreenState extends State<CrimeListScreen> {
  List<CrimeRecord> _allRecords = [];
  List<CrimeRecord> _filteredRecords = [];
  bool _isLoading = true;
  String? _selectedState;
  String? _selectedDistrict;
  String? _selectedType;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final records = await CrimeDataApi.load();
      if (!mounted) return;
      setState(() {
        _allRecords = records;
        _filteredRecords = records;
        _isLoading = false;
        _selectedState = null;
        _selectedDistrict = null;
        _selectedType = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackbar('Failed to load data: ${e.toString()}');
    }
  }

  void _applyFilters() {
    setState(() {
      _filteredRecords = _allRecords.where((record) {
        final stateMatch = _selectedState == null || record.state == _selectedState;
        final districtMatch = _selectedDistrict == null || record.district == _selectedDistrict;
        final typeMatch = _selectedType == null ||
            record.type.toLowerCase() == _selectedType?.toLowerCase();

        return stateMatch && districtMatch && typeMatch;
      }).toList();
    });
  }

  void _resetFilters() {
    setState(() {
      _selectedState = null;
      _selectedDistrict = null;
      _selectedType = null;
      _filteredRecords = _allRecords;
    });
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crime Data Analysis'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt_off),
            onPressed: _resetFilters,
            tooltip: 'Reset Filters',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'Refresh Data',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildFilterControls(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Results: ${_filteredRecords.length} records',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          if (_filteredRecords.length != _allRecords.length)
                            Text(
                              'Showing filtered data',
                              style: TextStyle(color: Theme.of(context).primaryColor),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (_selectedState != null)
                            Chip(label: Text('State: $_selectedState')),
                          if (_selectedDistrict != null)
                            Chip(label: Text('District: $_selectedDistrict')),
                          if (_selectedType != null)
                            Chip(label: Text('Type: ${_formatCrimeType(_selectedType!)}')),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _filteredRecords.isEmpty
                      ? const Center(child: Text('No matching records found'))
                      : ListView.builder(
                          itemCount: _filteredRecords.length,
                          itemBuilder: (context, index) {
                            final record = _filteredRecords[index];
                            return _buildListItem(record);
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterControls() {
    final states = _allRecords.map((r) => r.state).toSet().toList()..sort();
    final districts = _selectedState != null
        ? (_allRecords
                .where((r) => r.state == _selectedState)
                .map((r) => r.district)
                .toSet()
                .toList()
              ..sort())
        : (_allRecords.map((r) => r.district).toSet().toList()..sort());

    final types = _allRecords
        .map((r) => r.type.toLowerCase())
        .toSet()
        .toList()
      ..sort();

    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          if (states.isNotEmpty)
            _buildFilterDropdown('State', states, _selectedState, (value) {
              setState(() {
                _selectedState = value;
                _selectedDistrict = null;
              });
              _applyFilters();
            }),
          if (districts.isNotEmpty)
            _buildFilterDropdown('District', districts, _selectedDistrict, (value) {
              setState(() => _selectedDistrict = value);
              _applyFilters();
            }),
          if (types.isNotEmpty)
            _buildFilterDropdown(
              'Type',
              types,
              _selectedType,
              (value) {
                setState(() => _selectedType = value);
                _applyFilters();
              },
              formatDisplayValue: _formatCrimeType,
            ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown(
    String label,
    List<String> options,
    String? selectedValue,
    ValueChanged<String?> onChanged, {
    String Function(String)? formatDisplayValue,
  }) {
    return SizedBox(
      width: 160,
      child: DropdownButtonFormField<String>(
        decoration: InputDecoration(
          labelText: label,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        value: selectedValue,
        items: options
            .map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(formatDisplayValue != null ? formatDisplayValue(value) : value),
                ))
            .toList(),
        onChanged: onChanged,
        isExpanded: true,
      ),
    );
  }

  Widget _buildListItem(CrimeRecord record) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        title: Text(
          '${record.district}, ${record.state}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Type: ${_formatCrimeType(record.type)}'),
            Text(
              // ignore: unnecessary_null_comparison
              'Date: ${record.date != null ? DateFormat('MMM yyyy').format(record.date) : 'Unknown'}',
            ),
            Text('Category: ${_formatCrimeType(record.category)}'),
          ],
        ),
        trailing: Chip(
          label: Text(
            record.count.toString(),
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: Theme.of(context).primaryColor,
        ),
      ),
    );
  }

  String _formatCrimeType(String type) {
    return type.split('_').map((word) {
      if (word.isEmpty) return '';
      return '${word[0].toUpperCase()}${word.substring(1)}';
    }).join(' ');
  }
}
