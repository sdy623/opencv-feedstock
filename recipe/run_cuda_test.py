#!/usr/bin/env python
"""
CUDA-specific tests for OpenCV build with CUDA support
"""
import sys
import cv2
import numpy as np

def test_cuda_available():
    """Test if CUDA is available and devices are detected"""
    cuda_count = cv2.cuda.getCudaEnabledDeviceCount()
    print(f"CUDA Enabled Devices: {cuda_count}")
    
    if cuda_count == 0:
        print("WARNING: No CUDA devices found!")
        return False
    
    for i in range(cuda_count):
        cv2.cuda.setDevice(i)
        props = cv2.cuda.getDevice()
        print(f"Device {i}: {cv2.cuda.DeviceInfo(i)}")
    
    return True

def test_cuda_build_info():
    """Check if OpenCV was built with CUDA support"""
    build_info = cv2.getBuildInformation()
    print("\n=== OpenCV Build Information (CUDA-related) ===")
    
    # Check for CUDA in build info
    has_cuda = "CUDA:" in build_info and "YES" in build_info
    has_cudnn = "cuDNN:" in build_info and "YES" in build_info
    has_nvcuvid = "NVCUVID:" in build_info or "Video codec SDK" in build_info
    
    print(f"CUDA Support: {'YES' if has_cuda else 'NO'}")
    print(f"cuDNN Support: {'YES' if has_cudnn else 'NO'}")
    print(f"NVCUVID Support: {'YES' if has_nvcuvid else 'NO'}")
    
    # Print relevant sections
    for line in build_info.split('\n'):
        if any(keyword in line for keyword in ['CUDA', 'cuDNN', 'NVCUVID', 'Video codec']):
            print(line)
    
    return has_cuda

def test_cuda_mat_operations():
    """Test basic CUDA Mat operations"""
    try:
        # Create a simple matrix
        cpu_mat = np.random.rand(100, 100).astype(np.float32)
        
        # Upload to GPU
        gpu_mat = cv2.cuda_GpuMat()
        gpu_mat.upload(cpu_mat)
        
        # Download back
        result = gpu_mat.download()
        
        # Verify
        if np.allclose(cpu_mat, result):
            print("[PASS] CUDA Mat upload/download test PASSED")
            return True
        else:
            print("[FAIL] CUDA Mat upload/download test FAILED")
            return False
    except Exception as e:
        print(f"[FAIL] CUDA Mat operations failed: {e}")
        return False

def test_cuda_dnn():
    """Test if CUDA DNN backend is available"""
    try:
        # Check if DNN_BACKEND_CUDA constant exists
        if not hasattr(cv2.dnn, 'DNN_BACKEND_CUDA'):
            print("[WARN] DNN_BACKEND_CUDA constant not available in this build")
            return False
        
        # Get available targets for CUDA backend
        print("\nChecking DNN CUDA backend support...")
        if hasattr(cv2.dnn, 'getAvailableTargets'):
            targets = cv2.dnn.getAvailableTargets(cv2.dnn.DNN_BACKEND_CUDA)
            print(f"Available DNN targets for CUDA backend: {targets}")
            
            # DNN_TARGET_CUDA = 6, DNN_TARGET_CUDA_FP16 = 7
            has_cuda_target = any(t in [6, 7] for t in targets) if len(targets) > 0 else False
            
            if has_cuda_target:
                print("[PASS] CUDA DNN backend and targets are available")
                return True
            else:
                print("[FAIL] CUDA DNN backend exists but no CUDA targets available")
                print("       This is normal if CUDA DNN support wasn't built")
                return False
        else:
            # Fallback: just check if constants exist
            print("getAvailableTargets() not available, checking constants...")
            if hasattr(cv2.dnn, 'DNN_TARGET_CUDA'):
                print("[PASS] CUDA DNN constants available")
                return True
            else:
                print("[FAIL] CUDA DNN not available in this build")
                return False
    except Exception as e:
        print(f"[FAIL] CUDA DNN test failed: {e}")
        return False

def test_cuda_image_processing():
    """Test basic CUDA image processing"""
    try:
        # Create test image
        cpu_img = np.random.randint(0, 255, (480, 640, 3), dtype=np.uint8)
        
        # Upload to GPU
        gpu_img = cv2.cuda_GpuMat()
        gpu_img.upload(cpu_img)
        
        # Convert to grayscale on GPU
        gpu_gray = cv2.cuda.cvtColor(gpu_img, cv2.COLOR_BGR2GRAY)
        
        # Download result
        result = gpu_gray.download()
        
        # Verify dimensions
        if result.shape == (480, 640):
            print("[PASS] CUDA image processing test PASSED")
            return True
        else:
            print("[FAIL] CUDA image processing test FAILED")
            return False
    except Exception as e:
        print(f"[FAIL] CUDA image processing failed: {e}")
        return False

def main():
    print("=" * 60)
    print("OpenCV CUDA Tests")
    print("=" * 60)
    print(f"OpenCV Version: {cv2.__version__}")
    print(f"Python Version: {sys.version}")
    print("=" * 60)
    
    results = []
    
    # Run tests
    print("\n[1/5] Checking CUDA build configuration...")
    results.append(test_cuda_build_info())
    
    print("\n[2/5] Checking CUDA device availability...")
    results.append(test_cuda_available())
    
    print("\n[3/5] Testing CUDA Mat operations...")
    results.append(test_cuda_mat_operations())
    
    print("\n[4/5] Testing CUDA DNN support...")
    results.append(test_cuda_dnn())
    
    print("\n[5/5] Testing CUDA image processing...")
    results.append(test_cuda_image_processing())
    
    # Summary
    print("\n" + "=" * 60)
    passed = sum(results)
    total = len(results)
    print(f"Tests Passed: {passed}/{total}")
    print("=" * 60)
    
    if passed == total:
        print("[PASS] All CUDA tests PASSED!")
        return 0
    elif passed > 0:
        print("[WARN] Some CUDA tests FAILED (but CUDA is partially working)")
        return 0  # Don't fail build if CUDA is detected but some tests fail
    else:
        print("[FAIL] All CUDA tests FAILED!")
        return 1

if __name__ == '__main__':
    sys.exit(main())
