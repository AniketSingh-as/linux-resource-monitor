# Linux System Resource Monitoring and Alert System

This B.Tech Operating Systems lab project monitors overall CPU usage, memory usage, root filesystem usage and processes. The terminal refreshes to show the latest report. The log keeps a timestamped history, including warnings.

## Prerequisites and setup

Run in a native Ubuntu terminal or in an Ubuntu terminal under WSL 2, including VS Code’s WSL terminal. The script uses Bash and standard Ubuntu utilities and needs write access to the project directory. It runs without `sudo` or internet access. In WSL, the readings describe the Ubuntu environment and the filesystem mounted at its `/`.

From the project directory, run:

```bash
bash -n monitor.sh
bash monitor.sh
```

Press **Ctrl+C** to stop. From another working directory, pass the absolute path to the script, such as `bash /path/to/linux-resource-monitor/monitor.sh`. The script locates its configuration and log using its own directory. To inspect the log from the project directory, run `tail -n 40 logs/monitor.log`.

## Project structure

```text
linux-resource-monitor/
├── monitor.sh
├── config/
│   └── monitor.conf
├── logs/                 # Created on first successful startup
│   └── monitor.log       # Appended to each cycle
├── README.md
└── .gitignore
```

## Configuration

| Setting | Current value | Meaning |
| --- | ---: | --- |
| `CPU_THRESHOLD` | 80 | Warn at or above this CPU percentage |
| `MEMORY_THRESHOLD` | 75 | Warn at or above this memory percentage |
| `DISK_THRESHOLD` | 85 | Warn at or above this root filesystem percentage |
| `MONITOR_INTERVAL` | 0 | Extra seconds to wait after each report. The CPU sample takes one second. |
| `TOP_PROCESS_COUNT` | 5 | Maximum number of rows in the CPU-sorted process table |

Use `NAME=value` assignments. Blank lines and `#` comments are allowed. All five settings must be present. Use plain decimal integers without leading zeros. Thresholds accept `0` to `100`. The extra wait accepts `0` to `999999999` and the process limit accepts `1` to `999999999`. Restart the script after editing the file.

## Execution flow

1. Load and validate the settings. Create the log directory and use `trap` to handle Ctrl+C.
2. In each `while` loop cycle, take two CPU samples one second apart, then read memory, disk and processes. Check each available resource against its threshold once. Failed readings appear as `unavailable`.
3. Append one report to the log with `>>`. Run `clear` in an interactive terminal, then display that same report. When output is redirected, it stays plain text.
4. Call `sleep "$MONITOR_INTERVAL"` and repeat. With `MONITOR_INTERVAL=0`, each refresh takes about one second for CPU sampling plus command time. Ctrl+C prints a stop message and exits with status 130.

## First lab practice

Run these commands one at a time in Ubuntu. Each one supplies a different part of the dashboard.

| Command | What to look for |
| --- | --- |
| `free -b` | RAM is the computer's working memory. Find the total and available bytes on the `Mem:` row. |
| `df -P /` | Find the percentage of disk space used on the filesystem containing the root directory, `/`. |
| `ps -e -o pid,comm,pcpu,pmem --sort=-pcpu` | Each row represents a process, a program instance managed by Linux. PID is its ID. The highest CPU percentages appear first. |
| `grep '^cpu ' /proc/stat` | Run this twice. The CPU time counters increase as the processor works or sits idle. |

Try a tiny version of the dashboard in your terminal. Press **Ctrl+C** after a few seconds.

```bash
while true; do
    report=$(date)
    clear
    echo "$report"
    sleep 1
done
```

The loop saves the date in a variable, clears the screen, displays the date and waits one second. In the full script, `report=$(make_report)` captures a whole report. The script saves it with `>>` before displaying it. The CPU measurement already takes one second, so the extra delay is zero.

### Build up the four functions

1. **`show_usage`** compares one reading with its limit. In a practice copy, define the function and call `show_usage CPU 79 80`, then `show_usage CPU 80 80`. The answers are `OK` and `WARNING`. Inside the function, `$1` is the resource name, `$2` is the reading and `$3` is the limit.
2. **`cpu_usage`** reads the CPU counters twice. Suppose the total increases from 1,000 to 1,100 ticks and the idle counter increases from 300 to 320. Of the 100 ticks that elapsed, 20 were idle. That leaves 80 busy ticks, so usage is 80%.
3. **`make_report`** collects the readings, calls `show_usage` three times and prints the process table. The same `ps` output supplies both the top rows and the total process count.
4. **`read_settings`** runs once at startup. It removes comments, splits each setting into a name, an equals sign and a value, and checks the five settings. It prints the values in a fixed order. Bash uses `read` to put them in the matching variables.

### Reading the syntax

| Expression | Meaning |
| --- | --- |
| `awk` | Reads text one row at a time. Inside `awk`, `$2` means the second column of that row. |
| `NR`, `NF`, `END` | Current row number, number of fields in the row, and the block that runs after all rows have been read. |
| `/^[0-9]+$/` | Matches a value made entirely of digits. A check with `!~` rejects a value that fails this test. |
| `read ... <<< "$settings"` | Gives the saved text to `read`, which splits the words into variables. |
| `-z`, `-n`, `-t 1` | Check for an empty string, a nonempty string or a terminal connected to standard output. |
| `set -o pipefail` | Lets Bash detect a failure anywhere in a pipeline, including a failed command before `awk`. |
| `2>/dev/null` | Hides command errors from the dashboard. Failed measurements display as `unavailable`. |
| `LC_ALL=C` | Keeps command labels and numeric formatting consistent across machines. |

## Commands, Bash concepts and calculations

- **CPU** uses `grep` to select the aggregate `cpu` line in `/proc/stat`. `awk` sums user, nice, system, idle, I/O wait, IRQ, soft IRQ and steal time. Linux already includes guest time in the user and nice counters. The idle total is `idle + iowait`. The script calculates `100 × (change in total − change in idle) / change in total` over a one-second sample and rounds down. It rejects missing or malformed counters and invalid changes, such as a total that fails to increase.
- **Memory** uses `free -b` for byte counts. `awk` reads the `total` and `available` columns and calculates `100 × (total − available) / total`, rounded down. Available memory estimates what applications can use without swapping, including reclaimable memory.
- **Disk** uses `df -P /` for a consistent output format. `awk` extracts the capacity column. `df` supplies the rounded percentage using used and available blocks, so the filesystem’s reserved space can affect the result.
- **Processes** uses `ps -e` to list all visible processes and `--sort=-pcpu` to sort them by CPU usage. The table shows PID, command name, `%CPU` and `%MEM`. `awk` counts all data rows and limits the table to the configured number. The total includes sleeping and other process states. The `%CPU` from `ps` is averaged over each process’s lifetime. The overall CPU reading covers the one-second sample.
- **Bash** uses `|` to pass output between commands, `$(...)` to capture it and `if` to choose a status. `while` and `sleep` repeat the report, `trap` handles Ctrl+C, and `>>` appends to the log.

## Test the warnings safely

1. Stop any running monitor. In `config/monitor.conf`, record the existing thresholds and temporarily set `CPU_THRESHOLD`, `MEMORY_THRESHOLD` and `DISK_THRESHOLD` to `0`.
2. Run `bash monitor.sh`. Each available reading should show `WARNING` on the first report. This test uses the thresholds and requires no extra load or disk writes beyond the log.
3. Press Ctrl+C and check the saved warnings with `grep 'WARNING' logs/monitor.log`.
4. Restore the previous thresholds and restart the monitor.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Configuration error at startup | Check that `config/monitor.conf` is readable, all five settings are present and the values are in range. Save the file with LF line endings in VS Code. |
| Script cannot start | Run `bash -n monitor.sh` to check syntax. Confirm the terminal is running Ubuntu and the script uses LF line endings. |
| A reading shows `unavailable` | Check `head -n 1 /proc/stat`, `free -b`, `df -P /` or `ps -e` in the same Ubuntu terminal, depending on the reading. |
| Log cannot be created or written | Check that your user can write to the project directory, the `logs` directory and any existing `monitor.log`. Check available disk space with `df -P .`. |
| The terminal does not clear | Run directly in an Ubuntu terminal. If `TERM` is unset or `dumb`, or if output is redirected, reports print as plain text. |
| Log grows during long runs | Each cycle appends a report. Stop the monitor before moving the log to an archive. |

## Viva questions and answers

1. **Why does CPU monitoring take two samples?** `/proc/stat` contains cumulative counters. Subtracting snapshots gives the CPU time for the sample window.
2. **Why use the line labeled `cpu`?** It aggregates CPU time across all logical processors. The `cpu0`, `cpu1` and similar lines report individual processors.
3. **Which counters count as idle in this project?** The script adds idle and I/O wait, treating time spent waiting for I/O as idle for this calculation.
4. **Why exclude the separate guest counters from the CPU total?** Linux includes them in user and nice time already. Adding them separately counts them twice.
5. **Why calculate memory usage with available memory?** It includes reclaimable memory and better estimates what applications can still use.
6. **What does `df -P /` measure?** It shows block usage for the filesystem containing `/` in the portable `df` format.
7. **What does the total process count include?** All processes visible to `ps -e`, across states such as running, sleeping and stopped.
8. **Why can a process’s `%CPU` differ from the overall CPU figure?** `ps` uses the process’s lifetime, while the script measures overall utilization over one second.
9. **What does `grep` do here?** It selects the aggregate CPU line from `/proc/stat`.
10. **What does `awk` do here?** It extracts fields, performs calculations and counts or selects rows from the process snapshot.
11. **When is a threshold warning generated?** Whenever an available reading is greater than or equal to its threshold.
12. **What controls the reporting interval?** Each cycle takes one second to sample CPU, plus command time and any extra wait set by `MONITOR_INTERVAL`.
13. **What happens when you press Ctrl+C?** The terminal sends SIGINT. The `trap` prints a stop message and exits with status 130.
14. **How does the log preserve previous reports?** The `>>` operator appends text to the existing log and creates the file if needed.
15. **Can the script run from another directory?** Yes. It resolves configuration and logging paths from the location of `monitor.sh`.
