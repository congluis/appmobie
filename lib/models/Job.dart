class Job {
  final String id;
  final String company;
  final String title;
  final String location;
  final String salary;

  Job({
    required this.id,
    required this.company,
    required this.title,
    required this.location,
    required this.salary,
  });

  factory Job.fromMap(String id, Map<String, dynamic> m) {
    return Job(
      id: id,
      company: (m['Company'] ?? m['company'] ?? '') as String,
      title: (m['Job'] ?? m['job'] ?? '') as String,
      location: (m['Location'] ?? m['location'] ?? '') as String,
      salary: (m['Salary'] ?? m['salary'] ?? '') as String,
    );
  }
}
