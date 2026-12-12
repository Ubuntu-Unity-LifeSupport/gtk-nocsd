/*
 * test-env-toucher - a preloaded library whose constructor changes GTK_CSD
 * and LD_PRELOAD. run-inert.sh preloads it next to GTK-NoCSD in a process
 * named compiz to show that its environment comparison catches a library
 * that touches them.
 */
#include <stdlib.h>

__attribute__((constructor)) static void touch_environment(void)
{
	setenv("GTK_CSD", "touched", 1);
	setenv("LD_PRELOAD", "touched", 1);
}
