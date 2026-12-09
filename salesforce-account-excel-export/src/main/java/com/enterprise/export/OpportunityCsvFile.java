package com.enterprise.export;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.FileAlreadyExistsException;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Locale;
import java.util.concurrent.Semaphore;
import java.util.regex.Pattern;
import java.util.stream.Stream;

public final class OpportunityCsvFile {
    private static final Semaphore EXPORT_LOCK = new Semaphore(1, true);
    private static final DateTimeFormatter TIMESTAMP_FORMAT =
            DateTimeFormatter.ofPattern("uuuuMMdd_HHmmss", Locale.ROOT).withZone(ZoneOffset.UTC);
    private static final Pattern TIMESTAMP_PATTERN = Pattern.compile("\\d{8}_\\d{6}");
    private static final Pattern EXPORT_NAME_PATTERN =
            Pattern.compile("opportunity_\\d{8}_\\d{6}(?:_\\d+)?\\.csv");

    private OpportunityCsvFile() {
    }

    public static boolean acquire() throws InterruptedException {
        EXPORT_LOCK.acquire();
        return true;
    }

    public static boolean release() {
        EXPORT_LOCK.release();
        return true;
    }

    public static String publish(String directory, byte[] content) throws IOException {
        return publishForTimestamp(directory, TIMESTAMP_FORMAT.format(Instant.now()), content);
    }

    public static String publishForTimestamp(String directory, String timestamp, byte[] content) throws IOException {
        if (timestamp == null || !TIMESTAMP_PATTERN.matcher(timestamp).matches()) {
            throw new IllegalArgumentException("Invalid export timestamp");
        }

        Path folder = directoryPath(directory);
        Path staged = Files.createTempFile(folder, ".opportunity-", ".tmp");
        try {
            Files.write(staged, content);
            for (int attempt = 0; attempt < 100000; attempt++) {
                String suffix = attempt == 0 ? "" : "_" + String.format(Locale.ROOT, "%03d", attempt);
                String fileName = "opportunity_" + timestamp + suffix + ".csv";
                Path target = folder.resolve(fileName);
                if (Files.exists(target, LinkOption.NOFOLLOW_LINKS)) {
                    continue;
                }

                try {
                    Files.move(staged, target, StandardCopyOption.ATOMIC_MOVE);
                    return fileName;
                } catch (FileAlreadyExistsException collision) {
                    // A concurrent writer claimed this timestamp; try a suffix.
                }
            }
            throw new IOException("Unable to allocate a unique Opportunity CSV filename");
        } catch (IOException | RuntimeException | Error failure) {
            try {
                Files.deleteIfExists(staged);
            } catch (IOException | RuntimeException cleanupFailure) {
                failure.addSuppressed(cleanupFailure);
            }
            throw failure;
        }
    }

    public static String readExport(String directory, String fileName) throws IOException {
        Path target = exportPath(directory, fileName);
        BasicFileAttributes attributes = Files.readAttributes(target, BasicFileAttributes.class,
                LinkOption.NOFOLLOW_LINKS);
        if (!attributes.isRegularFile()) {
            throw new IOException("Export destination is not a regular file");
        }
        return Files.readString(target, StandardCharsets.UTF_8);
    }

    public static String[] listExports(String directory) throws IOException {
        Path folder = directoryPath(directory);
        try (Stream<Path> entries = Files.list(folder)) {
            return entries
                    .filter(path -> EXPORT_NAME_PATTERN.matcher(path.getFileName().toString()).matches())
                    .map(path -> path.getFileName().toString())
                    .sorted()
                    .toArray(String[]::new);
        }
    }

    public static String listExportsText(String directory) throws IOException {
        return String.join("\n", listExports(directory));
    }

    public static boolean deleteExport(String directory, String fileName) throws IOException {
        return Files.deleteIfExists(exportPath(directory, fileName));
    }

    private static Path directoryPath(String directory) throws IOException {
        Path folder = Paths.get(directory).toAbsolutePath().normalize();
        BasicFileAttributes attributes = Files.readAttributes(folder, BasicFileAttributes.class,
                LinkOption.NOFOLLOW_LINKS);
        if (!attributes.isDirectory()) {
            throw new IOException("Export destination is not a directory");
        }
        return folder;
    }

    private static Path exportPath(String directory, String fileName) throws IOException {
        if (fileName == null || !EXPORT_NAME_PATTERN.matcher(fileName).matches()) {
            throw new IllegalArgumentException("Invalid Opportunity export filename");
        }
        Path folder = directoryPath(directory);
        Path target = folder.resolve(fileName).normalize();
        if (!folder.equals(target.getParent()) || Files.isSymbolicLink(target)) {
            throw new IOException("Invalid Opportunity export destination");
        }
        return target;
    }
}
