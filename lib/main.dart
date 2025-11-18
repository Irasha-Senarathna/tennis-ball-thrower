import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const BallLauncherApp());
}

class BallLauncherApp extends StatelessWidget {
  const BallLauncherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ball Launcher Control',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const BallLauncherHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class BallLauncherHomePage extends StatefulWidget {
  const BallLauncherHomePage({super.key});

  @override
  State<BallLauncherHomePage> createState() => _BallLauncherHomePageState();
}

class _BallLauncherHomePageState extends State<BallLauncherHomePage> {
  // Bluetooth
  final FlutterBluetoothSerial _bluetooth = FlutterBluetoothSerial.instance;
  BluetoothConnection? connection;
  bool isConnected = false;
  bool isConnecting = false;
  List<BluetoothDevice> devices = [];

  // Control states
  double speedValue = 0; // 0=Stop, 1=Low, 2=Medium, 3=High
  int spinValue = 0; // 0=None, 1=Left, 2=Right
  int angleValue = 1; // 0=Left, 1=Middle, 2=Right, 3=Random

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    // Request permissions
    await Permission.bluetoothConnect.request();
    await Permission.bluetoothScan.request();
    await Permission.location.request();

    // Get paired devices
    try {
      List<BluetoothDevice> bondedDevices =
      await _bluetooth.getBondedDevices();
      setState(() {
        devices = bondedDevices;
      });
    } catch (e) {
      print("Error getting devices: $e");
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    setState(() {
      isConnecting = true;
    });

    try {
      connection = await BluetoothConnection.toAddress(device.address);
      setState(() {
        isConnected = true;
        isConnecting = false;
      });

      _showSnackBar('Connected to ${device.name}!', Colors.green);

      // Listen for responses from ESP32
      connection!.input!.listen((data) {
        String response = utf8.decode(data);
        print('ESP32: $response');
      }).onDone(() {
        setState(() {
          isConnected = false;
        });
        _showSnackBar('Connection lost', Colors.red);
      });
    } catch (e) {
      setState(() {
        isConnecting = false;
      });
      _showSnackBar('Connection failed: $e', Colors.red);
    }
  }

  void _disconnect() async {
    await connection?.close();
    setState(() {
      isConnected = false;
    });
    _showSnackBar('Disconnected', Colors.orange);
  }

  void _sendCommand(String command) {
    if (connection != null && connection!.isConnected) {
      connection!.output.add(Utf8Encoder().convert(command + "\n"));
      print('Sent: $command');
    } else {
      _showSnackBar('Not connected to ESP32!', Colors.red);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    connection?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🏓 Ball Launcher Control'),
        centerTitle: true,
        elevation: 2,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Connection Section
              _buildConnectionCard(),
              const SizedBox(height: 20),

              // Speed Control
              _buildSpeedCard(),
              const SizedBox(height: 20),

              // Spin Control
              _buildSpinCard(),
              const SizedBox(height: 20),

              // Angle Control
              _buildAngleCard(),
              const SizedBox(height: 30),

              // Emergency Stop
              _buildEmergencyStopButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Connection',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isConnected ? Colors.green : Colors.red,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isConnected ? Icons.bluetooth_connected : Icons
                            .bluetooth_disabled,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isConnected ? 'Connected' : 'Disconnected',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (isConnecting)
              const CircularProgressIndicator()
            else
              if (!isConnected)
                FilledButton.icon(
                  onPressed: _showDeviceListDialog,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: const Text('Connect to ESP32'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: _disconnect,
                  icon: const Icon(Icons.bluetooth_disabled),
                  label: const Text('Disconnect'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    minimumSize: const Size(double.infinity, 54),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  void _showDeviceListDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Select ESP32 Device'),
          content: SizedBox(
            width: double.maxFinite,
            child: devices.isEmpty
                ? const Padding(
              padding: EdgeInsets.all(20.0),
              child: Text(
                  'No paired devices found.\nPair ESP32 in Bluetooth settings first.'),
            )
                : ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (context, index) {
                BluetoothDevice device = devices[index];
                return ListTile(
                  leading: const Icon(Icons.bluetooth, color: Colors.blue),
                  title: Text(device.name ?? 'Unknown Device'),
                  subtitle: Text(device.address),
                  trailing: device.name?.contains('BallLauncher') ?? false
                      ? const Icon(Icons.sports_tennis, color: Colors.green)
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    _connectToDevice(device);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _initBluetooth();
              },
              child: const Text('Refresh'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSpeedCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.speed, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Speed Control',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Text('Stop', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: speedValue,
                    min: 0,
                    max: 3,
                    divisions: 3,
                    label: _getSpeedLabel(speedValue.round()),
                    onChanged: (value) {
                      setState(() {
                        speedValue = value;
                      });
                      _sendCommand('S${value.round()}');
                    },
                  ),
                ),
                const Text('High', style: TextStyle(fontSize: 12)),
              ],
            ),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Current: ${_getSpeedLabel(speedValue.round())}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getSpeedLabel(int value) {
    switch (value) {
      case 0:
        return 'Stop';
      case 1:
        return 'Low (30%)';
      case 2:
        return 'Medium (60%)';
      case 3:
        return 'High (90%)';
      default:
        return 'Unknown';
    }
  }

  Widget _buildSpinCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.rotate_90_degrees_ccw, color: Colors.orange),
                SizedBox(width: 8),
                Text(
                  'Spin Control',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _buildSpinButton('None', 0, Colors.grey),
                const SizedBox(width: 8),
                _buildSpinButton('Left ◀', 1, Colors.orange),
                const SizedBox(width: 8),
                _buildSpinButton('Right ▶', 2, Colors.orange),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpinButton(String label, int value, Color color) {
    bool isSelected = spinValue == value;
    return Expanded(
      child: FilledButton(
        onPressed: () {
          setState(() {
            spinValue = value;
          });
          _sendCommand('P$value');
        },
        style: FilledButton.styleFrom(
          backgroundColor: isSelected ? color : Colors.grey.shade300,
          foregroundColor: isSelected ? Colors.white : Colors.black87,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildAngleCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.my_location, color: Colors.purple),
                SizedBox(width: 8),
                Text(
                  'Angle Control',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _buildAngleButton('Left', 0, Icons.arrow_back, Colors.purple),
                const SizedBox(width: 8),
                _buildAngleButton(
                    'Middle', 1, Icons.radio_button_checked, Colors.purple),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildAngleButton(
                    'Right', 2, Icons.arrow_forward, Colors.purple),
                const SizedBox(width: 8),
                _buildAngleButton('Random', 3, Icons.shuffle, Colors.pink),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAngleButton(String label, int value, IconData icon,
      Color color) {
    bool isSelected = angleValue == value;
    return Expanded(
      child: FilledButton.icon(
        onPressed: () {
          setState(() {
            angleValue = value;
          });
          _sendCommand('A$value');
        },
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: isSelected ? color : Colors.grey.shade300,
          foregroundColor: isSelected ? Colors.white : Colors.black87,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _buildEmergencyStopButton() {
    return SizedBox(
      height: 60,
      child: FilledButton.icon(
        onPressed: () {
          setState(() {
            speedValue = 0;
          });
          _sendCommand('E');
          _showSnackBar('EMERGENCY STOP ACTIVATED!', Colors.red);
        },
        icon: const Icon(Icons.stop_circle, size: 32),
        label: const Text(
          'EMERGENCY STOP',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }
}