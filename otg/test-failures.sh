#!/bin/sh
# Run the driver's own 5 V on/off functions, taken from the patch, against a
# fake chip whose I2C bus fails at random. Usage: otg/test-failures.sh <patch>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
grep '^[+ ]' "$1" | cut -c2- >"$t/src"
grep -hE '^#define +(SM|PD|MUIC|SOURCE)_|^#define  PD_' "$t/src" >"$t/driver.h"
# Print the definition that starts with $1, not a declaration of it.
get() {
	awk -v s="$1" 'index($0, s) == 1 && !/;$/ { f = 1 } f { print } f && /^}/ { exit }' \
		"$t/src" | grep . || { echo "$1 not found" >&2; exit 1; }
}
{
	get 'struct gta4xl_otg {'
	get 'static int gta4xl_source_off('
	get 'static int gta4xl_source_on('
	get 'int gta4xl_sm5713_source('
	get 'int gta4xl_sm5713_source_check('
	get 'static void gta4xl_otg_stop('
	get 'static int gta4xl_otg_start('
	get 'static void gta4xl_otg_work('
} >"$t/driver.c"
cc -std=gnu11 -Wall -Wno-unused -I"$t" -o "$t/test" "$here/test-failures.c"
"$t/test"
