/*
 * stats.c - mean, median and mode (plus a few extras) of a list of integers.
 * Procedural version for MSCS-632 Assignment 7.
 *
 * Build:  gcc -std=c11 -Wall -Wextra -pedantic -O2 -ffp-contract=off -o c/stats c/stats.c -lm
 * Usage:  c/stats [--freq] [FILE]
 *
 * The integers are read into an array that grows with realloc, sorted with a
 * hand-written merge sort, and counted in one pass over the sorted array.
 * C has no garbage collector, so every buffer has one owner that frees it.
 */
#define _POSIX_C_SOURCE 200809L /* for getline */
#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { EXIT_BAD_INPUT = 1, EXIT_NO_FILE = 2, EXIT_USAGE = 64 };
#define BAR_WIDTH 30
#define SEPARATORS " \t\r\n,"

static const char USAGE[] = "usage: stats [--freq] [FILE]\n";
static const char HELP[] =
    "usage: stats [--freq] [FILE]\n"
    "\n"
    "Reads integers from FILE (or standard input when FILE is omitted or '-')\n"
    "and prints their count, sum, min, max, range, mean, median, mode, and\n"
    "population standard deviation. Values may be separated by spaces, tabs,\n"
    "commas, or newlines; '#' starts a comment that runs to the end of the line.\n"
    "Each value must be a whole number from -2147483648 to 2147483647.\n"
    "\n"
    "options:\n"
    "  --freq      also print a frequency table with a bar for each value\n"
    "  -h, --help  show this help and exit\n"
    "\n"
    "exit status: 0 success, 1 invalid or empty input, 2 file cannot be read,\n"
    "64 invalid command line\n";

/* ------------------------------------------------------------------ input */

/* Appends v to the array *values of length *len and capacity *cap, doubling
 * the capacity with realloc when it is full. Returns 0, or -1 when out of
 * memory, in which case *values is unchanged and still owned by the caller. */
static int append(int **values, size_t *len, size_t *cap, int v)
{
    if (*len == *cap) {
        size_t new_cap = *cap ? *cap * 2 : 16;
        int *grown = realloc(*values, new_cap * sizeof **values);
        if (grown == NULL)
            return -1;
        *values = grown;
        *cap = new_cap;
    }
    (*values)[(*len)++] = v;
    return 0;
}

/* Converts one token to an int. A valid token is an optional sign followed by
 * one or more decimal digits, and its value must fit in 32 bits. Prints an
 * error and returns -1 when the token is invalid. */
static int parse_int(const char *tok, long lineno, int *out)
{
    const char *p = tok;
    int negative = 0;
    if (*p == '+' || *p == '-')
        negative = (*p++ == '-');
    if (*p == '\0' || strspn(p, "0123456789") != strlen(p)) {
        fprintf(stderr, "error: line %ld: '%s' is not an integer\n", lineno, tok);
        return -1;
    }
    long long limit = negative ? -(long long)INT_MIN : INT_MAX;
    long long magnitude = 0;
    for (; *p != '\0'; p++) {
        magnitude = magnitude * 10 + (*p - '0');
        if (magnitude > limit) { /* stop before a long token can overflow */
            fprintf(stderr, "error: line %ld: %s is out of range (%d to %d)\n",
                    lineno, tok, INT_MIN, INT_MAX);
            return -1;
        }
    }
    *out = (int)(negative ? -magnitude : magnitude);
    return 0;
}

/* Reads every integer in `in` into a newly allocated array. On success it
 * returns 0 and the caller owns *values; on failure it frees everything it
 * allocated, prints an error and returns an exit status. */
static int read_values(FILE *in, const char *name, int **values, size_t *len)
{
    char *line = NULL; /* getline allocates and grows this buffer */
    size_t line_cap = 0;
    size_t cap = 0;
    long lineno = 0;
    int status = 0;

    *values = NULL;
    *len = 0;
    while (status == 0 && getline(&line, &line_cap, in) != -1) {
        lineno++;
        char *comment = strchr(line, '#');
        if (comment != NULL)
            *comment = '\0';
        for (char *tok = strtok(line, SEPARATORS); tok != NULL; tok = strtok(NULL, SEPARATORS)) {
            int v;
            if (parse_int(tok, lineno, &v) != 0) {
                status = EXIT_BAD_INPUT;
                break;
            }
            if (append(values, len, &cap, v) != 0) {
                fputs("error: out of memory\n", stderr);
                status = EXIT_BAD_INPUT;
                break;
            }
        }
    }
    if (status == 0 && ferror(in)) {
        fprintf(stderr, "error: cannot read '%s': %s\n", name, strerror(errno));
        status = EXIT_NO_FILE;
    }
    if (status == 0 && *len == 0) {
        fputs("error: no values to analyze\n", stderr);
        status = EXIT_BAD_INPUT;
    }
    free(line);
    if (status != 0) {
        free(*values);
        *values = NULL;
        *len = 0;
    }
    return status;
}

/* ---------------------------------------------------------- sorting, runs */

/* Sorts a[0..n) in ascending order with a top-down merge sort, using
 * tmp[0..n) as scratch space. */
static void merge_sort(int *a, int *tmp, size_t n)
{
    if (n < 2)
        return;
    size_t mid = n / 2;
    merge_sort(a, tmp, mid);
    merge_sort(a + mid, tmp, n - mid);
    size_t i = 0, j = mid, k = 0;
    while (i < mid && j < n)
        tmp[k++] = (a[j] < a[i]) ? a[j++] : a[i++];
    while (i < mid)
        tmp[k++] = a[i++];
    while (j < n)
        tmp[k++] = a[j++];
    memcpy(a, tmp, n * sizeof *a);
}

/* Returns a sorted copy of values[0..n) in new memory that the caller must
 * free, or NULL when out of memory. */
static int *sorted_copy(const int *values, size_t n)
{
    int *sorted = malloc(n * sizeof *sorted);
    int *tmp = malloc(n * sizeof *tmp);
    if (sorted == NULL || tmp == NULL) {
        free(sorted);
        free(tmp);
        return NULL;
    }
    memcpy(sorted, values, n * sizeof *sorted);
    merge_sort(sorted, tmp, n);
    free(tmp);
    return sorted;
}

/* In a sorted array, returns the index just past the run of values equal to
 * sorted[start]. The run's length is the value's count. */
static size_t run_end(const int *sorted, size_t n, size_t start)
{
    size_t end = start;
    while (end < n && sorted[end] == sorted[start])
        end++;
    return end;
}

/* ------------------------------------------------------------- statistics */

static long long sum(const int *values, size_t n)
{
    long long total = 0;
    for (size_t i = 0; i < n; i++)
        total += values[i];
    return total;
}

static double mean(const int *values, size_t n)
{
    return (double)sum(values, n) / (double)n;
}

static double median(const int *sorted, size_t n)
{
    if (n % 2 == 1)
        return sorted[n / 2];
    return ((double)sorted[n / 2 - 1] + (double)sorted[n / 2]) / 2.0;
}

/* Finds the mode(s) of a sorted array by counting runs of equal values.
 * Writes the modes in ascending order to modes (room for n ints), stores
 * their count in *top_count, and returns how many modes there are. */
static size_t mode(const int *sorted, size_t n, int *modes, size_t *top_count)
{
    size_t n_modes = 0;
    *top_count = 0;
    for (size_t start = 0, end; start < n; start = end) {
        end = run_end(sorted, n, start);
        size_t count = end - start;
        if (count > *top_count) { /* a new highest count: forget earlier modes */
            *top_count = count;
            n_modes = 0;
        }
        if (count == *top_count)
            modes[n_modes++] = sorted[start];
    }
    return n_modes;
}

/* Population standard deviation, summing in input order. */
static double std_dev(const int *values, size_t n, double mu)
{
    double squares = 0.0;
    for (size_t i = 0; i < n; i++) {
        double d = values[i] - mu;
        squares += d * d;
    }
    return sqrt(squares / (double)n);
}

/* ----------------------------------------------------------------- output */

static void print_mode(const int *modes, size_t n_modes, size_t top_count, size_t n)
{
    fputs("Mode:      ", stdout);
    if (top_count == 1 && n > 1) {
        puts("none (every value appears once)");
        return;
    }
    for (size_t i = 0; i < n_modes; i++)
        printf(i == 0 ? "%d" : ", %d", modes[i]);
    printf(n_modes > 1 ? " (each appears %zu time%s)\n" : " (appears %zu time%s)\n",
           top_count, top_count == 1 ? "" : "s");
}

static void print_frequencies(const int *sorted, size_t n, size_t top_count)
{
    printf("\n%8s %6s\n", "Value", "Count");
    for (size_t start = 0, end; start < n; start = end) {
        end = run_end(sorted, n, start);
        size_t count = end - start;
        size_t bar = (count * BAR_WIDTH + top_count - 1) / top_count; /* round up */
        printf("%8d %6zu  ", sorted[start], count);
        for (size_t i = 0; i < bar; i++)
            putchar('#');
        putchar('\n');
    }
}

/* ------------------------------------------------------------------- main */

int main(int argc, char **argv)
{
    int show_freq = 0;
    const char *path = NULL;
    for (int i = 1; i < argc; i++) {
        const char *arg = argv[i];
        if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0) {
            fputs(HELP, stdout);
            return 0;
        } else if (strcmp(arg, "--freq") == 0) {
            show_freq = 1;
        } else if (arg[0] == '-' && arg[1] != '\0') {
            fprintf(stderr, "error: unknown option '%s'\n%s", arg, USAGE);
            return EXIT_USAGE;
        } else if (path != NULL) {
            fprintf(stderr, "error: more than one input file\n%s", USAGE);
            return EXIT_USAGE;
        } else {
            path = arg;
        }
    }

    int use_stdin = (path == NULL || strcmp(path, "-") == 0);
    const char *name = use_stdin ? "standard input" : path;
    FILE *in = use_stdin ? stdin : fopen(path, "r");
    if (in == NULL) {
        fprintf(stderr, "error: cannot read '%s': %s\n", path, strerror(errno));
        return EXIT_NO_FILE;
    }
    int *values; /* owned by main from here on */
    size_t n;
    int status = read_values(in, name, &values, &n);
    if (!use_stdin)
        fclose(in);
    if (status != 0)
        return status;

    int *sorted = sorted_copy(values, n);
    int *modes = malloc(n * sizeof *modes);
    if (sorted == NULL || modes == NULL) {
        fputs("error: out of memory\n", stderr);
        free(modes);
        free(sorted);
        free(values);
        return EXIT_BAD_INPUT;
    }

    size_t top_count;
    size_t n_modes = mode(sorted, n, modes, &top_count);
    double mu = mean(values, n);

    printf("Input:     %s\n", name);
    printf("Count:     %zu\n", n);
    printf("Sum:       %lld\n", sum(values, n));
    printf("Min:       %d\n", sorted[0]);
    printf("Max:       %d\n", sorted[n - 1]);
    printf("Range:     %lld\n", (long long)sorted[n - 1] - sorted[0]);
    printf("Mean:      %.2f\n", mu);
    printf("Median:    %.2f\n", median(sorted, n));
    print_mode(modes, n_modes, top_count, n);
    printf("Std dev:   %.2f (population)\n", std_dev(values, n, mu));
    if (show_freq)
        print_frequencies(sorted, n, top_count);

    free(modes);
    free(sorted);
    free(values);
    return 0;
}
