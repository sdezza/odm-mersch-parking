import sys
from pathlib import Path

# Make DAG modules importable as plain modules (as the DAG processor does)
sys.path.insert(0, str(Path(__file__).parents[1] / "dags"))
