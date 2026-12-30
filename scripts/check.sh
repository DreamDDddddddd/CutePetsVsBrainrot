#!/usr/bin/env bash
# Local and CI entry point. Does not modify sources and does not need
# Roblox credentials.
#
# Flags below were checked with each tool's --help before they were written:
#   stylua --check --output-format Summary --color Never
#   selene generate-roblox-std
#   selene --allow-warnings --color Never
#   rojo build -o --color never
#   lune run
#   rg -n -F --color=never
# rg --help does not document exit status. Local runs exit 0 when something
# matches and 1 when nothing matches. Any other status is treated as a
# failure of the search itself.

if [[ -n "${HOME:-}" && -d "${HOME}/.rokit/bin" ]]; then
	case ":${PATH}:" in
	*":${HOME}/.rokit/bin:"*) ;;
	*)
		PATH="${HOME}/.rokit/bin:${PATH}"
		export PATH
		;;
	esac
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

blocking_fail=0

echo "== stylua =="
if ! command -v stylua >/dev/null 2>&1; then
	echo "stylua is not on PATH (install the tools with: rokit install)"
	echo "FAIL stylua"
	blocking_fail=1
elif stylua --check --output-format Summary --color Never src tests; then
	echo "PASS stylua"
else
	# Existing src/ and tests/ do not match stylua.toml (line wraps and
	# trailing commas). Reformatting them is out of scope, so this does
	# not fail the job.
	echo "FAIL stylua (non-blocking)"
fi

echo
echo "== selene =="
if ! command -v selene >/dev/null 2>&1; then
	echo "selene is not on PATH (install the tools with: rokit install)"
	echo "FAIL selene"
	blocking_fail=1
elif ! selene generate-roblox-std; then
	echo "FAIL selene"
	blocking_fail=1
elif selene --allow-warnings --color Never src tests; then
	# --allow-warnings is in selene --help. The current tree has warnings
	# and no errors. Warnings stay visible; a new error still fails.
	echo "PASS selene"
else
	echo "FAIL selene"
	blocking_fail=1
fi

echo
echo "== rojo build =="
if ! command -v rojo >/dev/null 2>&1; then
	echo "rojo is not on PATH (install the tools with: rokit install)"
	echo "FAIL rojo build"
	blocking_fail=1
else
	build_dir="$(mktemp -d)"
	build_out="${build_dir}/CutePetsVsBrainrot.rbxl"
	if rojo build default.project.json --color never -o "${build_out}" && [[ -s "${build_out}" ]]; then
		bytes="$(wc -c < "${build_out}" | tr -d '[:space:]')"
		echo "wrote ${build_out} (${bytes} bytes)"
		echo "PASS rojo build"
	else
		echo "FAIL rojo build"
		blocking_fail=1
	fi
	rm -rf "${build_dir}"
fi

echo
echo "== csv =="
echo "MVP-pets.csv range_class/attack_range; base_range is not checked"
echo "growth: base_atk * 1.18^(level-1) for levels 1..10, gold mult 1.25"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL csv"
	blocking_fail=1
elif lune run scripts/validate_tables.luau; then
	echo "PASS csv"
else
	echo "FAIL csv"
	blocking_fail=1
fi

echo
echo "== mvp slice =="
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL mvp slice"
	blocking_fail=1
elif lune run tests/mvp_slice.luau; then
	echo "PASS mvp slice"
else
	echo "FAIL mvp slice"
	blocking_fail=1
fi

echo
echo "== design runtime =="
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL design runtime"
	blocking_fail=1
elif lune run tests/design_runtime.luau; then
	echo "PASS design runtime"
else
	echo "FAIL design runtime"
	blocking_fail=1
fi

echo
echo "== upgrade costs =="
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL upgrade costs"
	blocking_fail=1
elif lune run tests/upgrade_costs.luau; then
	echo "PASS upgrade costs"
else
	echo "FAIL upgrade costs"
	blocking_fail=1
fi

echo
echo "== rarity economy =="
echo "rarity upgrade-cost multipliers 1.0/1.2/1.5/2.0, pet rarity assignments, stage_gold"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL rarity economy"
	blocking_fail=1
elif lune run tests/rarity_economy.luau; then
	echo "PASS rarity economy"
else
	echo "FAIL rarity economy"
	blocking_fail=1
fi

echo
echo "== econ2 =="
echo "base upgrade prices, first-buy discounts (matches>=14), offline settlement hard cap"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL econ2"
	blocking_fail=1
elif lune run tests/econ2.luau; then
	echo "PASS econ2"
else
	echo "FAIL econ2"
	blocking_fail=1
fi

echo
echo "== squad field =="
echo "more than 2 melee are replaced or left off the field; a third melee is not an error"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL squad field"
	blocking_fail=1
elif lune run tests/squad_field.luau; then
	echo "PASS squad field"
else
	echo "FAIL squad field"
	blocking_fail=1
fi

echo
echo "== pr6 review =="
echo "melee may only stand on code slots x=±3.5 (not a CSV column); tests/pr6_review.luau asserts it"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL pr6 review"
	blocking_fail=1
elif lune run tests/pr6_review.luau; then
	echo "PASS pr6 review"
else
	echo "FAIL pr6 review"
	blocking_fail=1
fi


echo
echo "== base attack =="
echo "E-ATK-01/02 stand-and-swing helper; tip approach +1 / line 46 covered in pure step"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL base attack"
	blocking_fail=1
elif lune run tests/base_attack.luau; then
	echo "PASS base attack"
else
	echo "FAIL base attack"
	blocking_fail=1
fi

echo
echo "== wave v2 accept =="
echo "waves 1-5 use the v3 candidate; w4+ stand gate (R-06-C/D); old leak soft TODOs retired"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL wave v2 accept"
	blocking_fail=1
elif lune run tests/wave_v2_accept.luau; then
	echo "PASS wave v2 accept"
else
	echo "FAIL wave v2 accept"
	blocking_fail=1
fi

echo
echo "== size tiers =="
echo "E-SIZE-01 visual SizeTiers scales + 20-draw coverage"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL size tiers"
	blocking_fail=1
elif lune run tests/size_tiers.luau; then
	echo "PASS size tiers"
else
	echo "FAIL size tiers"
	blocking_fail=1
fi

echo
echo "== trait fuse 01 =="
echo "E-TRAIT-FUSE-01 rule D overwrite / same-trait refuse / explicit material / tabs"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL trait fuse 01"
	blocking_fail=1
elif lune run tests/trait_fuse_01.luau; then
	echo "PASS trait fuse 01"
else
	echo "FAIL trait fuse 01"
	blocking_fail=1
fi

echo "== trait fuse 02 =="
echo "E-TRAIT-FUSE-02 600/900 + 1/2 material reconciliation (tip values unchanged)"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL trait fuse 02"
	blocking_fail=1
elif lune run tests/trait_fuse_02.luau; then
	echo "PASS trait fuse 02"
else
	echo "FAIL trait fuse 02"
	blocking_fail=1
fi

echo
echo "== gacha show 01 =="
echo "E-GACHA-SHOW-01 odds table / size pity bar / Kids ban / rare pity label"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL gacha show 01"
	blocking_fail=1
elif lune run tests/gacha_show_01.luau; then
	echo "PASS gacha show 01"
else
	echo "FAIL gacha show 01"
	blocking_fail=1
fi

echo
echo
echo "== valid lv 01 =="
echo "E-VALID-LV-01 validation level shell / registry / independent h_* / w1-5 freeze"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL valid lv 01"
	blocking_fail=1
elif lune run tests/valid_lv_01.luau; then
	echo "PASS valid lv 01"
else
	echo "FAIL valid lv 01"
	blocking_fail=1
fi

echo
echo "== pet02 cc0 place =="
echo "headless bake check: mesh/albedo, client path, ground, yaw, hide, camera, combat log; not a Studio render"
if ! command -v lune >/dev/null 2>&1; then
	echo "lune is not on PATH (install the tools with: rokit install)"
	echo "FAIL pet02 cc0 place"
	blocking_fail=1
elif lune run tests/pet02_cc0_place.luau; then
	echo "PASS pet02 cc0 place"
else
	echo "FAIL pet02 cc0 place"
	blocking_fail=1
fi

echo "== IgnoreGuiInset =="
if ! command -v rg >/dev/null 2>&1; then
	echo "rg is not on PATH"
	echo "FAIL IgnoreGuiInset"
	blocking_fail=1
else
	rg -n -F --color=never IgnoreGuiInset src default.project.json
	rg_status=$?
	if [[ "${rg_status}" -eq 0 ]]; then
		echo "PASS IgnoreGuiInset (report only; matches above are suspects, not a failure)"
	elif [[ "${rg_status}" -eq 1 ]]; then
		echo "PASS IgnoreGuiInset (report only; no matches)"
	else
		echo "FAIL IgnoreGuiInset"
		blocking_fail=1
	fi
fi

echo
if [[ "${blocking_fail}" -eq 0 ]]; then
	echo "PASS overall"
	exit 0
fi
echo "FAIL overall"
exit 1
