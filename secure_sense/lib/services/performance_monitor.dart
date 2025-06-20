
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class PerformanceMonitor extends StatefulWidget {
  final Widget child;
  
  const PerformanceMonitor({required this.child, super.key});
  
  @override
  State<PerformanceMonitor> createState() => _PerformanceMonitorState();
}

class _PerformanceMonitorState extends State<PerformanceMonitor> {
  
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onFrameRendered);
  }
  
  void _onFrameRendered(List<FrameTiming> timings) {
    if (timings.isNotEmpty) {
      final buildDuration = timings.last.buildDuration.inMilliseconds;
      if (buildDuration > 16) { // More than 16ms = dropping frames
        debugPrint('Frame build took ${buildDuration}ms - possible performance issue');
      }
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
  
  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameRendered);
    super.dispose();
  }
}