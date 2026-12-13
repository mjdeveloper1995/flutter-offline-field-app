import 'record.dart';

/// Checklist item types the app knows how to render.
abstract final class ItemType {
  static const yesNo = 'yes_no';
  static const text = 'text';
  static const number = 'number';
  static const photo = 'photo';
}

Map<String, Object?> _item(String id, String label, String type) => {
  'id': id,
  'label': label,
  'type': type,
};

Fields _job({
  required String id,
  required String title,
  required String customer,
  required String site,
  required String address,
  required DateTime scheduledAt,
  required String priority,
  required List<Map<String, Object?>> checklist,
  String status = 'todo',
  Fields answers = const {},
}) => {
  'id': id,
  'title': title,
  'customer': customer,
  'site': site,
  'address': address,
  'scheduledAt': scheduledAt.toUtc().toIso8601String(),
  'priority': priority,
  'status': status,
  'checklist': checklist,
  for (final e in answers.entries) 'a.${e.key}': e.value,
};

/// Realistic demo jobs, scheduled around [now].
List<Fields> demoJobs(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int dayOffset, int hour, [int minute = 0]) =>
      today.add(Duration(days: dayOffset, hours: hour, minutes: minute));

  final solar = [
    _item('panels_clean', 'Panels clean, no bird droppings', ItemType.yesNo),
    _item('inverter_ok', 'Inverter shows no fault codes', ItemType.yesNo),
    _item('output_kw', 'Output at noon (kW)', ItemType.number),
    _item('roof_photo', 'Photo of the array', ItemType.photo),
    _item('remarks', 'Remarks', ItemType.text),
  ];
  final fire = [
    _item('pressure_ok', 'Extinguisher gauges in green', ItemType.yesNo),
    _item('exits_clear', 'Fire exits clear and lit', ItemType.yesNo),
    _item('units', 'Units checked', ItemType.number),
    _item('tag_photo', 'Photo of service tag', ItemType.photo),
    _item('remarks', 'Remarks', ItemType.text),
  ];
  final lift = [
    _item('door_sensor', 'Door sensor stops the door', ItemType.yesNo),
    _item('alarm', 'Emergency alarm works', ItemType.yesNo),
    _item('levelling_mm', 'Levelling error (mm)', ItemType.number),
    _item('machine_photo', 'Photo of machine room', ItemType.photo),
    _item('remarks', 'Remarks', ItemType.text),
  ];
  final dg = [
    _item('oil_ok', 'Oil and coolant levels OK', ItemType.yesNo),
    _item('battery_ok', 'Battery terminals clean', ItemType.yesNo),
    _item('run_hours', 'Run hours on meter', ItemType.number),
    _item('panel_photo', 'Photo of control panel', ItemType.photo),
    _item('remarks', 'Remarks', ItemType.text),
  ];

  return [
    _job(
      id: 'JOB-1042',
      title: 'Rooftop solar inspection',
      customer: 'Sunrise Apartments',
      site: 'Tower B roof',
      address: 'Satellite Road, Ahmedabad',
      scheduledAt: at(0, 9, 30),
      priority: 'high',
      checklist: solar,
      status: 'in_progress',
      answers: {'panels_clean': true},
    ),
    _job(
      id: 'JOB-1043',
      title: 'Fire safety audit',
      customer: 'Lotus Business Park',
      site: 'Floors 1 to 4',
      address: 'SG Highway, Ahmedabad',
      scheduledAt: at(0, 11),
      priority: 'high',
      checklist: fire,
    ),
    _job(
      id: 'JOB-1044',
      title: 'Lift maintenance',
      customer: 'Shanti Residency',
      site: 'Lift 2, Block A',
      address: 'Vastrapur, Ahmedabad',
      scheduledAt: at(0, 14, 30),
      priority: 'normal',
      checklist: lift,
    ),
    _job(
      id: 'JOB-1045',
      title: 'DG set service',
      customer: 'City Care Hospital',
      site: 'Basement generator room',
      address: 'Navrangpura, Ahmedabad',
      scheduledAt: at(0, 17),
      priority: 'normal',
      checklist: dg,
    ),
    _job(
      id: 'JOB-1046',
      title: 'Rooftop solar inspection',
      customer: 'Green Valley School',
      site: 'Main building roof',
      address: 'Bopal, Ahmedabad',
      scheduledAt: at(1, 10),
      priority: 'low',
      checklist: solar,
    ),
    _job(
      id: 'JOB-1047',
      title: 'Fire safety audit',
      customer: 'Orbit Mall',
      site: 'Food court',
      address: 'Prahlad Nagar, Ahmedabad',
      scheduledAt: at(2, 12),
      priority: 'normal',
      checklist: fire,
    ),
    _job(
      id: 'JOB-1039',
      title: 'Lift maintenance',
      customer: 'Riverfront Offices',
      site: 'Lift 1',
      address: 'Ashram Road, Ahmedabad',
      scheduledAt: at(-1, 15),
      priority: 'normal',
      checklist: lift,
      status: 'done',
      answers: {
        'door_sensor': true,
        'alarm': true,
        'levelling_mm': 3,
        'remarks': 'All good. Rope wear within limits.',
      },
    ),
  ];
}
