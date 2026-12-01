--[[
	lute test tests/core/semver.test.luau

	Runtime SemVer validation, parsing and formatting (src/core/semver.luau).
]]

const test = require("@std/test")

const semver = require("../../src/core/semver")

-- stylua: ignore
const VALID = {
	"0.0.0", "1.2.3", "10.20.30", "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-0.3.7", "1.0.0-x.7.z.92",
	"1.0.0-alpha+001", "1.0.0+20130313144700", "1.0.0-beta+exp.sha.5114f85", "1.0.0-rc.1+build.1",
	"1.0.0-0alpha", "1.0.0--",
}

const INVALID: { { string } } = {
	{ "1.0", "Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH" },
	{ "v1.0.0", "Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH" },
	{ "01.0.0", "Malformed MAJOR:" },
	{ "1.02.0", "Malformed MINOR:" },
	{ "1.0.00", "Malformed PATCH:" },
	{ "1.0.0-", "Malformed pre-release:" },
	{ "1.0.0-01", "has leading zeros" },
	{ "1.0.0-alpha..1", "identifier is empty" },
	{ "1.0.0-al_pha", "is not alphanumeric" },
	{ "1.0.0+", "Malformed build metadata:" },
	{ "1.0.0.1", "after core" },
}

test.suite("semver", function(suite)
	suite:case("accepts valid versions", function(assert)
		for _, version in VALID do
			const ok, errs = semver.validate(version)
			assert.that(ok, `{version}: {table.concat(errs, "; ")}`)
			assert.eq(#errs, 0)
		end
	end)

	suite:case("rejects invalid versions with a reason", function(assert)
		for _, case in INVALID do
			const ok, errs = semver.validate(case[1])
			assert.eq(ok, false)
			assert.strContains(table.concat(errs, "\n"), case[2])
		end
	end)

	suite:case("reports every malformed core identifier at once", function(assert)
		const _, errs = semver.validate("01.02.03")
		const text = table.concat(errs, "\n")
		assert.strContains(text, "Malformed MAJOR:")
		assert.strContains(text, "Malformed MINOR:")
		assert.strContains(text, "Malformed PATCH:")
	end)

	suite:case("parses components", function(assert)
		assert.eq(semver.parse("1.2.3-rc.1+build.5"), {
			major = 1,
			minor = 2,
			patch = 3,
			prerelease = "rc.1",
			build = "build.5",
		})
		assert.eq(semver.parse("1.2.3"), { major = 1, minor = 2, patch = 3 })
		assert.eq(semver.parse("1.2.3+b"), { major = 1, minor = 2, patch = 3, build = "b" })
		assert.eq(semver.parse("1.2"), nil)
	end)

	suite:case("formats back to the same string", function(assert)
		for _, version in VALID do
			assert.eq(semver.format(semver.parse(version) :: semver.SemVer), version)
		end
	end)
end)
