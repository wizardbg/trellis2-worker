#!/usr/bin/env python3
"""Patch worker-comfyui handler.py (5.10.0) to return 3D files.

ComfyUI's Save3DAdvanced puts the exported GLB under the "3d" key of the node
output. The stock handler only understands "images" and drops everything else
("unhandled output keys: ['3d', ...]"), so a 3D workflow finishes as
success_no_images. This patch makes the handler collect "3d" entries too and
return them as base64 under final_result["3d"].

Usage: python3 patch_handler.py /handler.py
"""
import sys

path = sys.argv[1]
src = open(path, encoding="utf-8").read()

A = "    output_data = []\n"
assert src.count(A) == 1, "anchor A not found exactly once"
src = src.replace(A, A + "    output3d_data = []\n", 1)

B = "            # Check for other output types\n"
assert src.count(B) == 1, "anchor B not found exactly once"
insert = '''            # worker patch: return 3D files (Save3DAdvanced -> {"3d": [...]})
            if "3d" in node_output:
                for f_info in node_output.get("3d") or []:
                    try:
                        filename = f_info.get("filename")
                        subfolder = f_info.get("subfolder", "")
                        f_type = f_info.get("type", "output") or "output"
                        if not filename:
                            continue
                        fb = get_image_data(filename, subfolder, f_type)
                        if fb:
                            output3d_data.append({
                                "filename": filename,
                                "type": "base64",
                                "mime": "model/gltf-binary",
                                "data": base64.b64encode(fb).decode("utf-8"),
                            })
                            print(f"worker-comfyui - Encoded 3D file {filename} ({len(fb)} bytes) as base64")
                        else:
                            errors.append(f"Failed to fetch 3D file data for {filename}")
                    except Exception as e:
                        errors.append(f"3D output error: {e}")
'''
src = src.replace(B, insert + B, 1)

start_marker = "    final_result = {}\n"
end_marker = "    return final_result\n"
i = src.find(start_marker)
assert i >= 0, "final_result block not found"
j = src.find(end_marker, i)
assert j >= 0, "end of handler not found"
j += len(end_marker)
new_final = '''    final_result = {}

    if output_data:
        final_result["images"] = output_data
    if output3d_data:
        final_result["3d"] = output3d_data

    if errors:
        final_result["errors"] = errors
        print(f"worker-comfyui - Job completed with errors/warnings: {errors}")

    if not output_data and not output3d_data and errors:
        print(f"worker-comfyui - Job failed with no output.")
        return {
            "error": "Job processing failed",
            "details": errors,
        }
    elif not output_data and not output3d_data and not errors:
        print(
            f"worker-comfyui - Job completed successfully, but the workflow produced no outputs."
        )
        final_result["status"] = "success_no_output"
        final_result["images"] = []

    print(f"worker-comfyui - Job completed. Returning {len(output_data)} image(s), {len(output3d_data)} 3d file(s).")
    return final_result
'''
src = src[:i] + new_final + src[j:]
open(path, "w", encoding="utf-8").write(src)
print("patched", path)
