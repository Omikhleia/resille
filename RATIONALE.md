## Why *Résille* Uses Docker-containerization for Typesetting

Using Docker (or any OCI-compatible runtime, such as Podman) to run *Résille* is a deliberate architectural choice, not an instance of accidental complexity.

People often frown at Docker because they picture background daemons, heavyweight virtual machines, complex orchestration, etc. None of that is intrinsic to *Résille*’s use of containers.

*Résille* runs as a simple, ephemeral command-line process: mount the manuscript, generate the PDF, and exit. There is no need to adopt the broader Docker ecosystem, or understand containers, images, and volumes.

*Résille* uses containerization as a packaging and reproducibility mechanism, not as an infrastructure platform.

For a one-off flyer, this is perhaps overkill. But for a 300-page book you’ll work on for months or years, and reprint later, containerization is the cheapest insurance policy against the “it compiled fine last year” syndrome.

### 1. A Complete Typesetting Environment Is Difficult to Package and Distribute

A complete typesetting environment involves considerably more than the engine itself. It combines SILE, LuaRocks modules, native C or Rust bindings, system libraries, OpenType fonts, and auxiliary tools.

Maintaining native packages for every Linux distribution — not to say macOS or Windows — would be an enormous maintenance burden. Differences between operating systems, conflicting system libraries, and native compilation requirements would consume much of the project’s development effort.

A container image provides a single, canonical distribution channel. Anyone with an OCI-compatible runtime can use the same complete environment, regardless of their operating system.

### 2. Reproducibility and Long-Term Typographic Stability

A book depends on exact visual consistency, not merely on whether the software compiles and passes tests.

Book projects live longer than typical software lifecycles and operating system updates.
A novel can take months or years to write, edit, and proofread. Its typesetting environment should not change unpredictably during that time, nor should reproducing an earlier edition become a technical archaeology exercise.

Routine operating system updates, changes in system fonts, or minor library and Lua version upgrades can subtly affect hyphenation, kerning, line breaks, and ultimately pagination. Such changes can invalidate hours of carefully tuned widow and orphan adjustments, potentially months into a project.

A pinned *Résille* container image freezes the entire typesetting environment: the engine, Lua libraries, native dependencies, auxiliary tools, and fonts. This makes it possible to reproduce the same pagination today, months later, or years from now when preparing a new edition.

In other words, the container preserves the typesetting environment just as a printer would preserve the characteristics of a physical printing press.

### 3. Isolation Without Polluting the Host System

Installing the complete toolchain directly on a workstation means introducing LuaRocks, C compilers, development headers, specialized fonts, and potentially conflicting system libraries into the host operating system.

This creates unnecessary dependency management and can interfere with unrelated software. No one wants a “Dependency Soup” on their main machine.

Containerization keeps the entire stack isolated in a self-contained, disposable environment. The container mounts the manuscript, generates the PDF, and exits. *Résille* behaves much like a standalone command-line application rather than a permanent addition to the workstation.

Nor does this require a heavy background service: Podman offers a daemonless, cross-platform alternative, while Colima and OrbStack provide lightweight options specifically for macOS. All can use the same container images.

### 4. Frictionless Collaboration and Automated Proof Generation

A shared typesetting environment simplifies collaboration considerably.

Co-authors, editors, proofreaders, and contributors do not need to install and configure an entire typesetting toolchain on their own machines. Anyone with a compatible container runtime can generate the same press-ready PDF using a single command.

The same principle applies to continuous integration (CI). If the manuscript is maintained in a Git repository, the *Résille* container can automatically generate a fresh PDF proof whenever changes are pushed.

This makes it easy to distribute up-to-date proofs without requiring contributors to run the typesetting process themselves.

A pinned container image effectively turns the typesetting toolchain into a printing press that does not rust, drift, or unexpectedly change its behavior.
