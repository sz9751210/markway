"""Copies the tests to OUT, rewrites Swift Testing syntax to XCTest, and writes a runner listing every test."""
import pathlib, re, sys

out = pathlib.Path(sys.argv[1])
for old in out.glob("*.swift"):
    old.unlink()
calls = []
for path in sorted(pathlib.Path("Tests/ArcmarkTests").rglob("*.swift")):
    src = path.read_text()
    src = src.replace("import Testing", "import XCTest").replace("Issue.record(", "XCTFail(")
    src = src.replace("#expect(", "XCTAssertTrue(").replace("try #require(", "try XCTUnwrap(")
    src = re.sub(r"^\s*@(Suite|Test)(\(.*\))?\s*$", "", src, flags=re.M)
    suite = re.search(r"(?:class|struct) (\w+Tests)\b", src).group(1)
    names = re.findall(r"^\s*func (test\w+)\(\)", src, flags=re.M)
    calls += [f'        await run("{suite}.{n}") {{ try await {suite}().{n}() }}' for n in names]
    (out / path.name).write_text(f'#sourceLocation(file: "{path}", line: 1)\n' + src)
(out / "Runner.swift").write_text("""import XCTest
@main struct Runner {
    static var failed = 0
    static var total = 0
    static func run(_ name: String, _ body: () async throws -> Void) async {
        TestLog.failures = []
        do { try await body() } catch { TestLog.failures.append("threw \\(error)") }
        total += 1
        if !TestLog.failures.isEmpty {
            failed += 1
            print("FAIL \\(name)")
            // On GitHub, also shown on the page of the run.
            let mark = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == nil ? "     " : "::error::\\(name) "
            TestLog.failures.forEach { print(mark + $0) }
        }
    }
    static func main() async {
""" + "\n".join(calls) + """
        print("\\(total - failed) of \\(total) tests passed")
        exit(failed == 0 ? 0 : 1)
    }
}
""")
