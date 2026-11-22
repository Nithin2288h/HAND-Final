import os
import sys

# Add directory to sys.path
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from train_comparison import (
    train_and_compare_all,
    DISASTERS,
    MODEL_DIR,
    METADATA_PATH,
    DATASET_PATH
)

def train_and_evaluate(dataset_path=DATASET_PATH):
    """
    Unified training and evaluation interface for Flask /train and CLI execution.
    """
    return train_and_compare_all()

if __name__ == '__main__':
    train_and_evaluate()
