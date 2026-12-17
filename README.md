# Maximum safe dosing of serotonergic drugs, in CLP(R)

Given a patient's existing serotonergic regimen, this program computes the maximum safe
dose of each proposed drug — as a frontier over course lengths — or proves that no safe
dose exists.

## Setup

### uv
Install with the instructions [here](https://docs.astral.sh/uv/getting-started/installation/).

If you already have [Homebrew](https://brew.sh/) installed, just run this command:
```bash
brew install uv
```

### Python venv & packages
Use `uv` to set up the venv and get the packages:

```bash
uv sync
```

It also automatically creates the venv for you.

### SWI-Prolog
Install with the instructions [here](https://pyswip.readthedocs.io/en/stable/get_started.html#installing-swi-prolog).

With Homebrew, just run:

```bash
brew install swi-prolog
```

## Running it

First activate the venv:

```bash
source .venv/bin/activate
```

Then start the GUI: 

```bash
python main.py
```

## Test cases

Run the following command to run the automated tests:

```bash
for f in test_*.pl; do swipl -g run_tests -t halt $f; done
```