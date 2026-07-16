import os
import torch
import torch.nn as nn
import numpy as np
import coremltools as ct
from transformers import AutoModelForCausalLM

# 1. Configuration
MODEL_ID = "google/gemma-4-E4B"
OUTPUT_PATH = "Gemma4_E4B.mlpackage"

# Check if Apple Silicon GPU (MPS) is available
device = "mps" if torch.backends.mps.is_available() else "cpu"
print(f"Using Apple Silicon GPU (MPS) for local testing: {torch.backends.mps.is_available()}")

# 2. Load Model
# Note: Keep the base model on 'cpu' for coremltools tracing,
# but load it in float16 to save significant system RAM.
print(f"Loading Hugging Face model on CPU...")
model = AutoModelForCausalLM.from_pretrained(
    MODEL_ID,
    torch_dtype=torch.float16,
    low_cpu_mem_usage=True,
    device_map="cpu"
)
model.eval()
model.config.use_cache = False

# 3. Wrapper class for flat tuple/tensor outputs
class GemmaCoreMLWrapper(nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model
        
    def forward(self, input_ids):
        outputs = self.model(input_ids=input_ids)
        return outputs.logits

wrapper_model = GemmaCoreMLWrapper(model)
wrapper_model.eval()

# 4. CPU-based Tracing (Safest for Core ML conversion)
print("Tracing PyTorch model on CPU...")
query_length = 64
example_input = torch.randint(0, 30000, (1, query_length), dtype=torch.int32)

with torch.no_grad():
    traced_model = torch.jit.trace(wrapper_model, example_input)

# 5. Core ML Conversion
print("Converting to Core ML...")
input_shape = ct.Shape(shape=(1, ct.RangeDim(lower_bound=1, upper_bound=1024, default=query_length)))

mlmodel = ct.convert(
    traced_model,
    inputs=[ct.TensorType(name="input_ids", shape=input_shape, dtype=np.int32)],
    outputs=[ct.TensorType(name="logits")],
    compute_units=ct.ComputeUnit.ALL, # Automatically enables CPU, GPU, and Neural Engine
    minimum_deployment_target=ct.target.macOS14
)

# 6. Save package
print(f"Saving compiled Core ML package to {OUTPUT_PATH}...")
mlmodel.save(OUTPUT_PATH)
print("Success!")
