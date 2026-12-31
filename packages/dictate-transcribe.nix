# Loads the model before reading the audio, unlike transcribe-cli. This allows it to be
# started at the same time as the recording so that the model is ready once it ends.
{
  runCommandCC,
  writeText,
  callPackage,
}:
let
  source = writeText "dictate-transcribe.c" ''
    // Usage: dictate-transcribe <model> <auto|cpu> <file>
    //
    // Waits for stdin to be closed before reading the file, which contains 16 kHz mono s16
    // samples and gets deleted

    #include <stdint.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <transcribe.h>

    int main(int argc, char **argv) {
        if (argc != 4) {
            fprintf(stderr, "Usage: %s <model> <auto|cpu> <file>\n", argv[0]);
            return 2;
        }

        struct transcribe_model_load_params load;
        transcribe_model_load_params_init(&load);
        if (strcmp(argv[2], "cpu") == 0)
            load.backend = TRANSCRIBE_BACKEND_CPU;

        struct transcribe_session *session = NULL;
        transcribe_status status = transcribe_open(argv[1], &load, NULL, &session);
        if (status != TRANSCRIBE_OK) {
            fprintf(stderr, "Failed to load model: %s\n", transcribe_status_string(status));
            return 1;
        }

        while (getchar() != EOF) {
        }
        FILE *file = fopen(argv[3], "rb");
        if (!file) {
            perror("Failed to open recording");
            return 1;
        }
        remove(argv[3]);

        float *samples = NULL;
        size_t count = 0, capacity = 0, n;
        int16_t buffer[4096];
        while ((n = fread(buffer, sizeof(*buffer), 4096, file)) > 0) {
            if (count + n > capacity) {
                capacity = 2 * (count + n);
                samples = realloc(samples, capacity * sizeof(*samples));
                if (!samples) {
                    fprintf(stderr, "Out of memory\n");
                    return 1;
                }
            }
            for (size_t i = 0; i < n; i++)
                samples[count++] = buffer[i] / 32768.0f;
        }
        fclose(file);

        struct transcribe_run_params run;
        transcribe_run_params_init(&run);
        run.language = "en";
        run.timestamps = TRANSCRIBE_TIMESTAMPS_NONE;
        // Removes stutters and filler words
        run.transcript_style = TRANSCRIBE_TRANSCRIPT_STYLE_CLEAN;

        status = transcribe_run(session, samples, (int)count, &run);
        // Most of the text is better than none
        if (status == TRANSCRIBE_OK || status == TRANSCRIBE_ERR_OUTPUT_TRUNCATED)
            puts(transcribe_full_text(session));
        else
            fprintf(stderr, "Failed to transcribe: %s\n", transcribe_status_string(status));

        transcribe_close(session);
        free(samples);
        return status != TRANSCRIBE_OK && status != TRANSCRIBE_ERR_OUTPUT_TRUNCATED;
    }
  '';
in
runCommandCC "dictate-transcribe"
  {
    buildInputs = [ (callPackage ./transcribe-cpp.nix { }) ];
    meta.mainProgram = "dictate-transcribe";
  }
  ''
    mkdir -p $out/bin
    $CC -O2 -Wall -Wextra -Werror ${source} -ltranscribe -o $out/bin/dictate-transcribe
  ''
