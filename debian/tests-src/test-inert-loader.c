/*
 * test-inert-loader - load a GTK3 test plugin the way compiz loads its
 * plugins: dlopen with RTLD_NOW and without RTLD_GLOBAL, so GTK is only in
 * the plugin's local scope. Links nothing but libdl. Run as a copy named
 * "compiz" (GTK-NoCSD must stay inert) and under another name (the control).
 *
 * usage: <name> <plugin.so>
 */
#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s <plugin.so>\n", argv[0]);
		return 2;
	}

	void *plugin = dlopen(argv[1], RTLD_NOW);
	if (plugin == NULL) {
		fprintf(stderr, "dlopen %s: %s\n", argv[1], dlerror());
		return 2;
	}

	int (*run)(void) = (int (*)(void)) dlsym(plugin, "test_inert_run");
	if (run == NULL) {
		fprintf(stderr, "no test_inert_run in %s\n", argv[1]);
		return 2;
	}

	return run();
}
