List<CronTrigger> existing = [
  SELECT Id
  FROM CronTrigger
  WHERE CronJobDetail.Name = 'Archive Request Cleanup Hourly'
];
if (existing.isEmpty()) {
  System.schedule(
    'Archive Request Cleanup Hourly',
    '0 15 * * * ?',
    new ArchiveRequestCleanupBatch()
  );
}
