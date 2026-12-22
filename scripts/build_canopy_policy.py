"""Build the small local enemy policy used by Canopy Ruins (requires onnx)."""
from pathlib import Path

from onnx import TensorProto, checker, helper, save

# Input: horizontal proximity, vertical alignment, unobstructed line of sight.
# Output scores: patrol and chase. Coefficients are authored for this level.
weights = helper.make_tensor("weights", TensorProto.FLOAT, [3, 2], [0, 1.6, 0, 0.9, 0, 1.2])
bias = helper.make_tensor("bias", TensorProto.FLOAT, [2], [0, -2.05])
graph = helper.make_graph(
    [helper.make_node("Gemm", ["observations", "weights", "bias"], ["scores"])],
    "canopy_guard_policy",
    [helper.make_tensor_value_info("observations", TensorProto.FLOAT, [1, 3])],
    [helper.make_tensor_value_info("scores", TensorProto.FLOAT, [1, 2])],
    [weights, bias],
)
model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 13)], ir_version=8)
checker.check_model(model)
save(model, Path(__file__).resolve().parents[1] / "assets/platformer/canopy_guard.onnx")
