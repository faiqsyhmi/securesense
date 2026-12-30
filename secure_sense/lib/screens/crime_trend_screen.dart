import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../services/crime_data_api.dart';
import '../../model/crime_record.dart';

enum ChartType {
  line('Line Chart', Icons.show_chart),
  bar('Bar Chart', Icons.bar_chart),
  pie('Pie Chart', Icons.pie_chart),
  area('Area Chart', Icons.area_chart),
  scatter('Scatter Plot', Icons.scatter_plot);

  const ChartType(this.label, this.icon);
  final String label;
  final IconData icon;
}

class CrimeTrendScreen extends StatefulWidget {
  const CrimeTrendScreen({super.key});

  @override
  State<CrimeTrendScreen> createState() => _CrimeTrendScreenState();
}

class _CrimeTrendScreenState extends State<CrimeTrendScreen>
    with SingleTickerProviderStateMixin {
  late Future<List<CrimeRecord>> _crimeDataFuture;
  late AnimationController _animationController;
  late Animation<double> _animation;
  ChartType _selectedChartType = ChartType.line;

  @override
  void initState() {
    super.initState();
    _crimeDataFuture = CrimeDataApi.load();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );
    _animation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOutCubic,
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

List<FlSpot> _processData(List<CrimeRecord> records) {
  final groupedData = <DateTime, int>{};
  for (final record in records) {
    // Use the first day of the month for consistency
    final monthStart = DateTime(record.date.year, record.date.month, 1);
    groupedData[monthStart] = (groupedData[monthStart] ?? 0) + record.count;
  }
  final sortedDates = groupedData.keys.toList()..sort();
  return sortedDates.map((date) {
    return FlSpot(
      date.millisecondsSinceEpoch.toDouble(),
      groupedData[date]!.toDouble(),
    );
  }).toList();
}

List<BarChartGroupData> _processBarData(List<CrimeRecord> records) {
  final groupedData = <DateTime, int>{};
  for (final record in records) {
    // Use the first day of the month for consistency
    final monthStart = DateTime(record.date.year, record.date.month, 1);
    groupedData[monthStart] = (groupedData[monthStart] ?? 0) + record.count;
  }
  final sortedDates = groupedData.keys.toList()..sort();
  return sortedDates.asMap().entries.map((entry) {
    final index = entry.key;
    final date = entry.value;
    final count = groupedData[date]!;
    return BarChartGroupData(
      x: index,
      barRods: [
        BarChartRodData(
          toY: count.toDouble(),
          color: Theme.of(context).primaryColor,
          width: 16,
          borderRadius: BorderRadius.circular(4),
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: groupedData.values.reduce((a, b) => a > b ? a : b).toDouble(),
            color: Colors.grey.withValues(alpha: 0.1),
          ),
        ),
      ],
    );
  }).toList();
}

List<PieChartSectionData> _processPieData(List<CrimeRecord> records) {
  final groupedData = <DateTime, int>{};
  for (final record in records) {
    // Use the first day of the month for consistency
    final monthStart = DateTime(record.date.year, record.date.month, 1);
    groupedData[monthStart] = (groupedData[monthStart] ?? 0) + record.count;
  }
  
  final total = groupedData.values.fold(0, (sum, count) => sum + count);
  final colors = [
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.teal,
    Colors.pink,
    Colors.amber,
    Colors.indigo,
    Colors.cyan,
  ];
  
  return groupedData.entries.take(10).toList().asMap().entries.map((entry) {
    final index = entry.key;
    final mapEntry = entry.value;
    final percentage = (mapEntry.value / total) * 100;
    
    return PieChartSectionData(
      color: colors[index % colors.length],
      value: mapEntry.value.toDouble(),
      title: '${percentage.toStringAsFixed(1)}%',
      radius: 100,
      titleStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
  }).toList();
}

  Widget _buildStatsCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartTypeSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ChartType.values.map((type) {
            final isSelected = _selectedChartType == type;
            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedChartType = type;
                });
                _animationController.reset();
                _animationController.forward();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.only(right: 12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected 
                      ? Theme.of(context).primaryColor 
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected 
                        ? Theme.of(context).primaryColor 
                        : Colors.grey.withValues(alpha: 0.3),
                  ),
                  boxShadow: isSelected ? [
                    BoxShadow(
                      color: Theme.of(context).primaryColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ] : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      type.icon,
                      color: isSelected 
                          ? Colors.white 
                          : Theme.of(context).iconTheme.color,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      type.label,
                      style: TextStyle(
                        color: isSelected 
                            ? Colors.white 
                            : Theme.of(context).textTheme.bodyMedium?.color,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

Widget _buildLineChart(List<FlSpot> spots) {
  final maxY = spots.map((spot) => spot.y).reduce((a, b) => a > b ? a : b);
  final minY = spots.map((spot) => spot.y).reduce((a, b) => a < b ? a : b);
  final horizontalInterval = maxY > 0 ? maxY / 5 : 1.0;
  final leftTitlesInterval = maxY > 0 ? maxY / 4 : 1.0;

  return SizedBox(
    height: 300,
    child: LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: true,
          horizontalInterval: horizontalInterval,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: Colors.grey.withValues(alpha: 0.2),
              strokeWidth: 1,
            );
          },
          getDrawingVerticalLine: (value) {
            return FlLine(
              color: Colors.grey.withValues(alpha: 0.1),
              strokeWidth: 1,
            );
          },
        ),
        titlesData: FlTitlesData(
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              interval: leftTitlesInterval,
              getTitlesWidget: (value, meta) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    NumberFormat.compact().format(value),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50, // Increased for two-line format
              interval: _getSmartXAxisInterval(spots),
              getTitlesWidget: (value, meta) {
                final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    DateFormat('MMM\nyy').format(date),
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots.map((spot) => FlSpot(
              spot.x,
              spot.y * _animation.value,
            )).toList(),
            isCurved: true,
            curveSmoothness: 0.3,
            color: Theme.of(context).primaryColor,
            barWidth: 3,
            belowBarData: BarAreaData(
              show: _selectedChartType == ChartType.area,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Theme.of(context).primaryColor.withValues(alpha: 0.3),
                  Theme.of(context).primaryColor.withValues(alpha: 0.05),
                ],
              ),
            ),
            dotData: FlDotData(
              show: _selectedChartType == ChartType.scatter,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 6,
                  color: Theme.of(context).primaryColor,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              },
            ),
          ),
        ],
        minX: spots.first.x,
        maxX: spots.last.x,
        minY: minY * 0.9,
        maxY: maxY > 0 ? maxY * 1.1 : 1.0,
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (touchedSpot) => Theme.of(context).cardColor,
            tooltipBorderRadius: BorderRadius.circular(8),
            tooltipPadding: const EdgeInsets.all(8),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final date = DateTime.fromMillisecondsSinceEpoch(spot.x.toInt());
                return LineTooltipItem(
                  '${DateFormat('MMM yyyy').format(date)}\n${NumberFormat('#,###').format(spot.y)} incidents',
                  TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark 
                        ? Colors.white 
                        : Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                );
              }).toList();
            },
          ),
        ),
      ),
    ),
  );
}

Widget _buildBarChart(List<CrimeRecord> records) {
  final barData = _processBarData(records);
  final groupedData = <DateTime, int>{};
  for (final record in records) {
    // Use the first day of the month for consistency
    final monthStart = DateTime(record.date.year, record.date.month, 1);
    groupedData[monthStart] = (groupedData[monthStart] ?? 0) + record.count;
  }
  final sortedDates = groupedData.keys.toList()..sort();
  final maxY = groupedData.values.reduce((a, b) => a > b ? a : b).toDouble();

  return SizedBox(
    height: 300,
    child: BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY * 1.1,
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => Theme.of(context).cardColor,
            tooltipBorderRadius: BorderRadius.circular(8),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final date = sortedDates[group.x.toInt()];
              return BarTooltipItem(
                '${DateFormat('MMM yy').format(date)}\n${NumberFormat('#,###').format(rod.toY)} incidents', // Changed to MMM yy
                TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark 
                      ? Colors.white 
                      : Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              interval: maxY > 0 ? maxY / 4 : 1.0,
              getTitlesWidget: (value, meta) {
                return Text(
                  NumberFormat.compact().format(value),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              interval: _getSmartBarInterval(sortedDates.length),
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index >= 0 && index < sortedDates.length) {
                  final date = sortedDates[index];
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      DateFormat('MMM\nyy').format(date),
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return const SizedBox();
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: barData.map((group) {
          return BarChartGroupData(
            x: group.x,
            barRods: group.barRods.map((rod) {
              return BarChartRodData(
                toY: rod.toY * _animation.value,
                color: rod.color,
                width: rod.width,
                borderRadius: rod.borderRadius,
                backDrawRodData: rod.backDrawRodData,
              );
            }).toList(),
          );
        }).toList(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 5,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: Colors.grey.withValues(alpha: 0.2),
              strokeWidth: 1,
            );
          },
        ),
      ),
    ),
  );
}

Widget _buildPieChart(List<CrimeRecord> records) {
  final pieData = _processPieData(records);
  
  // Get time period labels for legend with consistent date processing
  final groupedData = <DateTime, int>{};
  for (final record in records) {
    // Use the first day of the month for consistency
    final monthStart = DateTime(record.date.year, record.date.month, 1);
    groupedData[monthStart] = (groupedData[monthStart] ?? 0) + record.count;
  }
  final sortedDates = groupedData.keys.toList()..sort();
  final selectedDates = _getSelectedDatesForPie(sortedDates);
  
  return SizedBox(
    height: 300,
    child: Row(
      children: [
        Expanded(
          flex: 3,
          child: PieChart(
            PieChartData(
              sections: pieData.map((section) {
                return PieChartSectionData(
                  color: section.color,
                  value: section.value * _animation.value,
                  title: section.title,
                  radius: section.radius * _animation.value,
                  titleStyle: section.titleStyle,
                );
              }).toList(),
              sectionsSpace: 2,
              centerSpaceRadius: 0,
              pieTouchData: PieTouchData(
                touchCallback: (FlTouchEvent event, pieTouchResponse) {
                  // Handle touch events if needed
                },
              ),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: selectedDates.take(pieData.length).toList().asMap().entries.map((entry) {
              final index = entry.key;
              final date = entry.value;
              final section = pieData[index];
              
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: section.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        DateFormat('MMM yy').format(date), // Consistent with other charts
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    ),
  );
}

  Widget _buildChart(List<CrimeRecord> records) {
    final spots = _processData(records);

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    _selectedChartType.icon,
                    color: Theme.of(context).primaryColor,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _selectedChartType.label,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildChartContent(records, spots),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChartContent(List<CrimeRecord> records, List<FlSpot> spots) {
    switch (_selectedChartType) {
      case ChartType.line:
      case ChartType.area:
      case ChartType.scatter:
        return _buildLineChart(spots);
      case ChartType.bar:
        return _buildBarChart(records);
      case ChartType.pie:
        return _buildPieChart(records);
    }
  }


  Widget _buildStatsRow(List<CrimeRecord> records) {
    final totalCrimes = records.fold<int>(0, (sum, record) => sum + record.count);
    final uniqueMonths = records
        .map((r) => DateTime(r.date.year, r.date.month))
        .toSet()
        .length;
    final avgPerMonth = uniqueMonths > 0 ? totalCrimes / uniqueMonths : 0.0;
    final latestMonthCrimes = records.isNotEmpty 
        ? records
            .where((r) => DateTime(r.date.year, r.date.month) == 
                DateTime(records.last.date.year, records.last.date.month))
            .fold<int>(0, (sum, record) => sum + record.count)
        : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildStatsCard(
              'Total Crimes',
              NumberFormat('#,###').format(totalCrimes),
              Icons.warning_rounded,
              Colors.red,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatsCard(
              'Avg/Month',
              NumberFormat('#,###').format(avgPerMonth.round()),
              Icons.trending_up_rounded,
              Colors.orange,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatsCard(
              'Latest Month',
              NumberFormat('#,###').format(latestMonthCrimes),
              Icons.schedule_rounded,
              Colors.blue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(String error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: Colors.red,
            size: 80,
          ),
          const SizedBox(height: 16),
          Text(
            'Oops! Something went wrong',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600]),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              setState(() {
                _crimeDataFuture = CrimeDataApi.load();
              });
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Crime Trend Analysis'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: FutureBuilder<List<CrimeRecord>>(
        future: _crimeDataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading crime data...'),
                ],
              ),
            );
          }
          if (snapshot.hasError) {
            return _buildErrorWidget(snapshot.error.toString());
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return _buildErrorWidget('No crime data available');
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                _buildStatsRow(snapshot.data!),
                const SizedBox(height: 20),
                _buildChartTypeSelector(),
                _buildChart(snapshot.data!),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }
}

double _getSmartBarInterval(int dataCount) {
  if (dataCount <= 1) return 1.0;
  
  // Aim for 4-6 labels max to prevent overcrowding
  final targetLabels = 5;
  final interval = (dataCount / targetLabels).ceil().toDouble();
  
  // Ensure minimum interval of 1
  return interval < 1 ? 1.0 : interval;
}

List<DateTime> _getSelectedDatesForPie(List<DateTime> allDates) {
  if (allDates.length <= 10) return allDates;
  
  // Select evenly distributed dates for pie chart legend
  final interval = (allDates.length / 10).ceil();
  final selectedDates = <DateTime>[];
  
  for (int i = 0; i < allDates.length; i += interval) {
    selectedDates.add(allDates[i]);
    if (selectedDates.length >= 10) break;
  }
  
  return selectedDates;
}

double _getSmartXAxisInterval(List<FlSpot> spots) {
  if (spots.length <= 1) return 31536000000; // 1 year in milliseconds
  
  // Get the actual time span of the data
  final range = spots.last.x - spots.first.x;
  
  // Calculate optimal number of labels (4-8 labels)
  final targetLabels = 6;
  
  // Find the best interval that aligns with actual data points
  final intervals = [
    30.44 * 24 * 60 * 60 * 1000,      // 1 month
    91.31 * 24 * 60 * 60 * 1000,      // 3 months
    182.62 * 24 * 60 * 60 * 1000,     // 6 months
    365.25 * 24 * 60 * 60 * 1000,     // 1 year
    730.5 * 24 * 60 * 60 * 1000,      // 2 years
  ];
  
  // Choose the interval that gives us closest to target labels
  double bestInterval = intervals[0];
  double bestDiff = double.infinity;
  
  for (final interval in intervals) {
    final labelCount = range / interval;
    final diff = (labelCount - targetLabels).abs();
    if (diff < bestDiff) {
      bestDiff = diff;
      bestInterval = interval;
    }
  }
  
  return bestInterval;
}