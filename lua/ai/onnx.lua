--[[
  lua/ai/onnx.lua
  Envoltorio mínimo de ONNX Runtime para LuaJIT (FFI), pensado para LÖVE 11.x.

  API pública:
    onnx.is_available([opts])                  -> ok, info|error
    onnx.load_model(path, [opts])              -> Model
    onnx.load_model_from_bytes(bytes, [opts])  -> Model
    onnx.run(model, inputs)                    -> resultado
    onnx.shutdown()

  Entrada de ejemplo:
    model:run({ x = { data = {1, 2, 3, 4}, shape = {2, 2} } })
    -- o, si el modelo tiene una sola entrada:
    model:run({ data = {1, 2, 3, 4}, shape = {2, 2} })

  Salida:
    { outputs = { { name=, dtype=, type_id=, shape=, data= }, ... },
      by_name = { [nombre] = misma_tabla }, [1] = misma_tabla, ... }

  Notas:
  * Probado con ONNX Runtime 1.32.0 (win-x64). El ABI de las funciones usadas
    (primeras 101 entradas de OrtApi) es estable desde hace varias versiones.
  * Se admiten tensores numéricos y booleanos; cadenas y float16 quedan fuera
    de este primer hito.
  * Los modelos con pesos externos deben cargarse desde ruta (load_model).
]]

local ffi_ok, ffi = pcall(require, "ffi")

if not ffi_ok then
  local Unsupported = {}
  local msg = "ONNX Runtime requiere LuaJIT con FFI (no disponible en este intérprete)."
  function Unsupported.is_available() return false, msg end
  function Unsupported.load_model() error(msg, 2) end
  function Unsupported.load_model_from_bytes() error(msg, 2) end
  function Unsupported.run() error(msg, 2) end
  function Unsupported.shutdown() end
  return Unsupported
end

local M = {}

local MAX_API_VERSION = 32
local LOG_LEVEL_WARNING = 2
local ORT_DEVICE_ALLOCATOR = 0
local ORT_MEM_TYPE_DEFAULT = 0
local ORT_ENABLE_ALL = 99
local ORT_PARALLEL = 1

local DTYPE = {
  [1]  = { name = "float32", ctype = "float" },
  [2]  = { name = "uint8",   ctype = "uint8_t" },
  [3]  = { name = "int8",    ctype = "int8_t" },
  [4]  = { name = "uint16",  ctype = "uint16_t" },
  [5]  = { name = "int16",   ctype = "int16_t" },
  [6]  = { name = "int32",   ctype = "int32_t" },
  [7]  = { name = "int64",   ctype = "int64_t" },
  [9]  = { name = "bool",    ctype = "uint8_t" },
  [11] = { name = "float64", ctype = "double" },
  [12] = { name = "uint32",  ctype = "uint32_t" },
  [13] = { name = "uint64",  ctype = "uint64_t" },
}

local DTYPE_BY_NAME = {
  float32 = 1, float = 1,
  uint8 = 2, int8 = 3, uint16 = 4, int16 = 5, int32 = 6, int64 = 7,
  bool = 9, boolean = 9, float64 = 11, double = 11,
  uint32 = 12, uint64 = 13,
}

-- En Windows x64 (el objetivo del proyecto) solo existe una convención de llamada.
-- LuaJIT de LÖVE 11.5 no maneja bien el atributo __stdcall en FFI x64, así que
-- se usa la convención por defecto (la ABI x64 es la misma).
local CC = ""

local CDEFS = ([[
typedef struct OrtStatus OrtStatus;
typedef struct OrtEnv OrtEnv;
typedef struct OrtSession OrtSession;
typedef struct OrtSessionOptions OrtSessionOptions;
typedef struct OrtTypeInfo OrtTypeInfo;
typedef struct OrtTensorTypeAndShapeInfo OrtTensorTypeAndShapeInfo;
typedef struct OrtValue OrtValue;
typedef struct OrtMemoryInfo OrtMemoryInfo;
typedef struct OrtAllocator OrtAllocator;
typedef struct OrtRunOptions OrtRunOptions;
typedef struct OrtApi OrtApi;
typedef struct OrtApiBase OrtApiBase;

struct OrtApiBase {
  const OrtApi* (CC *GetApi)(uint32_t version);
  const char* (CC *GetVersionString)(void);
};

/* Las primeras 101 entradas de OrtApi (ONNX Runtime 1.32 / ORT_API_VERSION 32).
   Las entradas que no usamos se guardan como void* para conservar los offsets. */
struct OrtApi {
  void* CreateStatus;                                                              /* 0 */
  void* GetErrorCode;                                                              /* 1 */
  const char* (CC *GetErrorMessage)(const OrtStatus* status);                      /* 2 */
  OrtStatus* (CC *CreateEnv)(int logging_level, const char* logid, OrtEnv** out);  /* 3 */
  void* CreateEnvWithCustomLogger;                                                 /* 4 */
  void* EnableTelemetryEvents;                                                     /* 5 */
  void* DisableTelemetryEvents;                                                    /* 6 */
  OrtStatus* (CC *CreateSession)(const OrtEnv* env, const void* model_path, const OrtSessionOptions* options, OrtSession** out); /* 7 */
  OrtStatus* (CC *CreateSessionFromArray)(const OrtEnv* env, const void* model_data, size_t model_data_length, const OrtSessionOptions* options, OrtSession** out); /* 8 */
  OrtStatus* (CC *Run)(OrtSession* session, const void* run_options, const char* const* input_names, const OrtValue* const* inputs, size_t input_len, const char* const* output_names, size_t output_names_len, OrtValue** outputs); /* 9 */
  OrtStatus* (CC *CreateSessionOptions)(OrtSessionOptions** out);                  /* 10 */
  void* SetOptimizedModelFilePath;                                                 /* 11 */
  void* CloneSessionOptions;                                                       /* 12 */
  OrtStatus* (CC *SetSessionExecutionMode)(OrtSessionOptions* options, int execution_mode); /* 13 */
  void* EnableProfiling;                                                           /* 14 */
  void* DisableProfiling;                                                          /* 15 */
  void* EnableMemPattern;                                                          /* 16 */
  void* DisableMemPattern;                                                         /* 17 */
  OrtStatus* (CC *EnableCpuMemArena)(OrtSessionOptions* options);                  /* 18 */
  void* DisableCpuMemArena;                                                        /* 19 */
  void* SetSessionLogId;                                                           /* 20 */
  void* SetSessionLogVerbosityLevel;                                               /* 21 */
  void* SetSessionLogSeverityLevel;                                                /* 22 */
  OrtStatus* (CC *SetSessionGraphOptimizationLevel)(OrtSessionOptions* options, int level); /* 23 */
  OrtStatus* (CC *SetIntraOpNumThreads)(OrtSessionOptions* options, int n);        /* 24 */
  OrtStatus* (CC *SetInterOpNumThreads)(OrtSessionOptions* options, int n);        /* 25 */
  void* CreateCustomOpDomain;                                                      /* 26 */
  void* CustomOpDomain_Add;                                                        /* 27 */
  void* AddCustomOpDomain;                                                         /* 28 */
  void* RegisterCustomOpsLibrary;                                                  /* 29 */
  OrtStatus* (CC *SessionGetInputCount)(const OrtSession* session, size_t* out);   /* 30 */
  OrtStatus* (CC *SessionGetOutputCount)(const OrtSession* session, size_t* out);  /* 31 */
  void* SessionGetOverridableInitializerCount;                                     /* 32 */
  OrtStatus* (CC *SessionGetInputTypeInfo)(const OrtSession* session, size_t index, OrtTypeInfo** type_info);  /* 33 */
  OrtStatus* (CC *SessionGetOutputTypeInfo)(const OrtSession* session, size_t index, OrtTypeInfo** type_info); /* 34 */
  void* SessionGetOverridableInitializerTypeInfo;                                  /* 35 */
  OrtStatus* (CC *SessionGetInputName)(const OrtSession* session, size_t index, OrtAllocator* allocator, char** value);  /* 36 */
  OrtStatus* (CC *SessionGetOutputName)(const OrtSession* session, size_t index, OrtAllocator* allocator, char** value); /* 37 */
  void* SessionGetOverridableInitializerName;                                      /* 38 */
  void* CreateRunOptions;                                                          /* 39 */
  void* RunOptionsSetRunLogVerbosityLevel;                                         /* 40 */
  void* RunOptionsSetRunLogSeverityLevel;                                          /* 41 */
  void* RunOptionsSetRunTag;                                                       /* 42 */
  void* RunOptionsGetRunLogVerbosityLevel;                                         /* 43 */
  void* RunOptionsGetRunLogSeverityLevel;                                          /* 44 */
  void* RunOptionsGetRunTag;                                                       /* 45 */
  void* RunOptionsSetTerminate;                                                    /* 46 */
  void* RunOptionsUnsetTerminate;                                                  /* 47 */
  void* CreateTensorAsOrtValue;                                                    /* 48 */
  OrtStatus* (CC *CreateTensorWithDataAsOrtValue)(const OrtMemoryInfo* info, void* p_data, size_t p_data_len, const int64_t* shape, size_t shape_len, int type, OrtValue** out); /* 49 */
  void* IsTensor;                                                                  /* 50 */
  OrtStatus* (CC *GetTensorMutableData)(OrtValue* value, void** out);              /* 51 */
  void* FillStringTensor;                                                          /* 52 */
  void* GetStringTensorDataLength;                                                 /* 53 */
  void* GetStringTensorContent;                                                    /* 54 */
  OrtStatus* (CC *CastTypeInfoToTensorInfo)(const OrtTypeInfo* type_info, const OrtTensorTypeAndShapeInfo** out); /* 55 */
  OrtStatus* (CC *GetOnnxTypeFromTypeInfo)(const OrtTypeInfo* type_info, int* out);/* 56 */
  void* CreateTensorTypeAndShapeInfo;                                              /* 57 */
  void* SetTensorElementType;                                                      /* 58 */
  void* SetDimensions;                                                             /* 59 */
  OrtStatus* (CC *GetTensorElementType)(const OrtTensorTypeAndShapeInfo* info, int* out); /* 60 */
  OrtStatus* (CC *GetDimensionsCount)(const OrtTensorTypeAndShapeInfo* info, size_t* out); /* 61 */
  OrtStatus* (CC *GetDimensions)(const OrtTensorTypeAndShapeInfo* info, int64_t* dim_values, size_t dim_values_length); /* 62 */
  void* GetSymbolicDimensions;                                                     /* 63 */
  OrtStatus* (CC *GetTensorShapeElementCount)(const OrtTensorTypeAndShapeInfo* info, size_t* out); /* 64 */
  OrtStatus* (CC *GetTensorTypeAndShape)(const OrtValue* value, OrtTensorTypeAndShapeInfo** out); /* 65 */
  void* GetTypeInfo;                                                               /* 66 */
  void* GetValueType;                                                              /* 67 */
  void* CreateMemoryInfo;                                                          /* 68 */
  OrtStatus* (CC *CreateCpuMemoryInfo)(int allocator_type, int mem_type, OrtMemoryInfo** out); /* 69 */
  void* CompareMemoryInfo;                                                         /* 70 */
  void* MemoryInfoGetName;                                                         /* 71 */
  void* MemoryInfoGetId;                                                           /* 72 */
  void* MemoryInfoGetMemType;                                                      /* 73 */
  void* MemoryInfoGetType;                                                         /* 74 */
  void* AllocatorAlloc;                                                            /* 75 */
  OrtStatus* (CC *AllocatorFree)(OrtAllocator* ort_allocator, void* p);            /* 76 */
  void* AllocatorGetInfo;                                                          /* 77 */
  OrtStatus* (CC *GetAllocatorWithDefaultOptions)(OrtAllocator** out);             /* 78 */
  void* AddFreeDimensionOverride;                                                  /* 79 */
  void* GetValue;                                                                  /* 80 */
  void* GetValueCount;                                                             /* 81 */
  void* CreateValue;                                                               /* 82 */
  void* CreateOpaqueValue;                                                         /* 83 */
  void* GetOpaqueValue;                                                            /* 84 */
  void* KernelInfoGetAttribute_float;                                              /* 85 */
  void* KernelInfoGetAttribute_int64;                                              /* 86 */
  void* KernelInfoGetAttribute_string;                                             /* 87 */
  void* KernelContext_GetInputCount;                                               /* 88 */
  void* KernelContext_GetOutputCount;                                              /* 89 */
  void* KernelContext_GetInput;                                                    /* 90 */
  void* KernelContext_GetOutput;                                                   /* 91 */
  void (CC *ReleaseEnv)(OrtEnv* input);                                            /* 92 */
  void (CC *ReleaseStatus)(OrtStatus* input);                                      /* 93 */
  void (CC *ReleaseMemoryInfo)(OrtMemoryInfo* input);                              /* 94 */
  void (CC *ReleaseSession)(OrtSession* input);                                    /* 95 */
  void (CC *ReleaseValue)(OrtValue* input);                                        /* 96 */
  void (CC *ReleaseRunOptions)(OrtRunOptions* input);                              /* 97 */
  void (CC *ReleaseTypeInfo)(OrtTypeInfo* input);                                  /* 98 */
  void (CC *ReleaseTensorTypeAndShapeInfo)(OrtTensorTypeAndShapeInfo* input);      /* 99 */
  void (CC *ReleaseSessionOptions)(OrtSessionOptions* input);                      /* 100 */
};

const OrtApiBase* OrtGetApiBase(void);
int MultiByteToWideChar(unsigned int code_page, unsigned long flags, const char* multibyte, int multibyte_len, void* widechar, int widechar_len);
]]):gsub("CC", CC)

local cdefs_installed = false
local function ensure_cdefs()
  if cdefs_installed then return end
  ffi.cdef(CDEFS)
  cdefs_installed = true
end

local state = {
  api = nil,
  apiVersion = nil,
  runtimeVersion = nil,
  dllPath = nil,
  lib = nil,
  env = nil,
  memoryInfo = nil,
  allocator = nil,
  initError = nil,
}

local function dbg(...)
  if os.getenv("MOTOR2D_ONNX_DEBUG") == "1" then
    print("[onnx]", ...)
    io.stdout:flush()
  end
end

local function file_exists(path)
  if not path then return false end
  local f = io.open(path, "rb")
  if f then f:close(); return true end
  return false
end

local function default_candidates(opts)
  local list = {}
  local function add(p) if p and p ~= "" then list[#list + 1] = p end end
  if opts and opts.library_path then add(opts.library_path) end
  if opts and opts.search_paths then
    for _, p in ipairs(opts.search_paths) do add(p) end
  end
  add(os.getenv("ORT_DLL"))

  local names
  if ffi.os == "Windows" then
    names = { "onnxruntime.dll" }
  elseif ffi.os == "OSX" then
    names = { "libonnxruntime.dylib", "libonnxruntime.so" }
  else
    names = { "libonnxruntime.so", "onnxruntime.so" }
  end

  local roots = { ".", "runtime/onnx", "runtime" }
  if love and love.filesystem and love.filesystem.getSource then
    local ok, src = pcall(love.filesystem.getSource)
    if ok and src then
      add(src .. "/runtime/onnx/" .. names[1])
      add(src .. "/" .. names[1])
    end
  end
  for _, name in ipairs(names) do
    for _, root in ipairs(roots) do
      add(root .. "/" .. name)
    end
  end
  return list
end

local function resolve_library(opts)
  for _, path in ipairs(default_candidates(opts)) do
    if file_exists(path) then return path end
  end
  return nil, "No se encontró onnxruntime.dll. Coloca la librería en runtime/onnx/ o indica opts.library_path."
end

local function status_error(api, status)
  local msg = ffi.string(api[0].GetErrorMessage(status))
  api[0].ReleaseStatus(status)
  return msg
end

local function check(api, status)
  if status ~= nil then
    error(status_error(api, status), 0)
  end
end

local function close_env()
  if state.api ~= nil then
    if state.memoryInfo ~= nil then
      state.api[0].ReleaseMemoryInfo(state.memoryInfo)
      state.memoryInfo = nil
    end
    state.env = state.env -- (se conserva la referencia mientras el módulo siga cargado)
  end
  state.allocator = nil
end

local function utf8_to_wide(path)
  local kernel32 = ffi.load("kernel32")
  local CP_UTF8 = 65001
  local n = kernel32.MultiByteToWideChar(CP_UTF8, 0, path, #path, nil, 0)
  if n <= 0 then error("No se pudo convertir la ruta a UTF-16: " .. path, 0) end
  local buf = ffi.new("uint16_t[?]", n + 1)
  local written = kernel32.MultiByteToWideChar(CP_UTF8, 0, path, #path, buf, n)
  if written <= 0 then error("No se pudo convertir la ruta a UTF-16: " .. path, 0) end
  buf[n] = 0
  return buf
end

-- Obtiene OrtGetApiBase y una referencia a la librería cargada.
local function load_api_base(path)
  local ok, lib = pcall(ffi.load, path)
  dbg("ffi.load", path, ok, lib)
  if not ok then
    return nil, nil, "No se pudo cargar ONNX Runtime (" .. tostring(lib) .. ")"
  end
  local okBase, base = pcall(function() return lib.OrtGetApiBase() end)
  dbg("OrtGetApiBase", okBase, base)
  if not okBase or base == nil then
    return nil, nil, "onnxruntime no expone OrtGetApiBase(): " .. tostring(base)
  end
  return base, lib, nil
end

--- Inicializa la librería, el entorno y la información de memoria CPU.
function M.init(opts)
  if state.api ~= nil then
    return true, {
      runtime = state.runtimeVersion,
      api_version = state.apiVersion,
      library = state.dllPath,
    }
  end

  opts = opts or {}
  ensure_cdefs()

  local path, err = resolve_library(opts)
  dbg("resolved", path, err)
  if not path then
    state.initError = err
    return false, err
  end

  local base, lib, loadErr = load_api_base(path)
  dbg("api base", base, loadErr)
  if not base then
    state.initError = loadErr
    return false, state.initError
  end

  local api, apiVersion
  for version = MAX_API_VERSION, 1, -1 do
    local candidate = base[0].GetApi(version)
    if candidate ~= nil then
      api = candidate
      apiVersion = version
      break
    end
  end
  dbg("api", api, "version", apiVersion)
  if api == nil then
    state.initError = "ONNX Runtime no ofrece ninguna versión de API compatible."
    return false, state.initError
  end

  local runtimeVersion = ffi.string(base[0].GetVersionString())
  dbg("runtime", runtimeVersion)
  local envPtr = ffi.new("OrtEnv*[1]")
  local okInit, initErr = pcall(function()
    dbg("CreateEnv")
    check(api, api[0].CreateEnv(LOG_LEVEL_WARNING, "motor2d-lumen", envPtr))
    dbg("CreateCpuMemoryInfo")
    local memPtr = ffi.new("OrtMemoryInfo*[1]")
    check(api, api[0].CreateCpuMemoryInfo(ORT_DEVICE_ALLOCATOR, ORT_MEM_TYPE_DEFAULT, memPtr))
    dbg("GetAllocator")
    local allocPtr = ffi.new("OrtAllocator*[1]")
    check(api, api[0].GetAllocatorWithDefaultOptions(allocPtr))
    state.memoryInfo = memPtr[0]
    state.allocator = allocPtr[0]
  end)
  if not okInit then
    if envPtr[0] ~= nil then api[0].ReleaseEnv(envPtr[0]) end
    state.initError = "No se pudo inicializar ONNX Runtime: " .. tostring(initErr)
    return false, state.initError
  end

  state.api = api
  state.apiVersion = apiVersion
  state.runtimeVersion = runtimeVersion
  state.dllPath = path
  state.lib = lib
  state.env = envPtr[0]
  state.initError = nil
  return true, {
    runtime = runtimeVersion,
    api_version = apiVersion,
    library = path,
  }
end

--- Devuelve si el runtime está disponible y su información básica.
function M.is_available(opts)
  local ok, info = M.init(opts)
  if ok then return true, info end
  return false, info
end

function M.runtime_version()
  if state.api == nil then return nil end
  return state.runtimeVersion
end

local function to_ort_path(path)
  if ffi.os ~= "Windows" then
    local n = #path
    local buf = ffi.new("char[?]", n + 1)
    ffi.copy(buf, path, n)
    buf[n] = 0
    return buf
  end
  return utf8_to_wide(path)
end

local function read_tensor_meta(api, session, allocator, isOutput, index)
  local typeInfoPtr = ffi.new("OrtTypeInfo*[1]")
  local getName
  if isOutput then
    check(api, api[0].SessionGetOutputTypeInfo(session, index, typeInfoPtr))
  else
    check(api, api[0].SessionGetInputTypeInfo(session, index, typeInfoPtr))
  end
  local typeInfo = typeInfoPtr[0]
  local onnxType = ffi.new("int[1]")
  local tensorInfoPtr = ffi.new("const OrtTensorTypeAndShapeInfo*[1]")
  local info = nil
  local ok, err = pcall(function()
    check(api, api[0].GetOnnxTypeFromTypeInfo(typeInfo, onnxType))
    check(api, api[0].CastTypeInfoToTensorInfo(typeInfo, tensorInfoPtr))
    if tensorInfoPtr[0] == nil then
      error("Solo se admiten entradas/salidas de tipo tensor.", 0)
    end
    local tinfo = tensorInfoPtr[0]
    local typeId = ffi.new("int[1]")
    check(api, api[0].GetTensorElementType(tinfo, typeId))
    local ndim = ffi.new("size_t[1]")
    check(api, api[0].GetDimensionsCount(tinfo, ndim))
    local dims = {}
    if ndim[0] > 0 then
      local dimBuf = ffi.new("int64_t[?]", ndim[0])
      check(api, api[0].GetDimensions(tinfo, dimBuf, ndim[0]))
      for j = 0, tonumber(ndim[0]) - 1 do dims[j + 1] = tonumber(dimBuf[j]) end
    end
    local namePtr = ffi.new("char*[1]")
    if isOutput then
      check(api, api[0].SessionGetOutputName(session, index, allocator, namePtr))
    else
      check(api, api[0].SessionGetInputName(session, index, allocator, namePtr))
    end
    local name = ffi.string(namePtr[0])
    check(api, api[0].AllocatorFree(allocator, namePtr[0]))
    local meta = DTYPE[typeId[0]]
    info = {
      name = name,
      type_id = typeId[0],
      dtype = meta and meta.name or ("unknown(" .. tostring(typeId[0]) .. ")"),
      shape = dims,
    }
  end)
  api[0].ReleaseTypeInfo(typeInfo)
  if not ok then error(err, 0) end
  return info
end

local Model = {}
Model.__index = Model

local function create_session(opts, pathOrNil, bytesOrNil)
  local ok, err = M.init(opts)
  if not ok then error(err, 0) end
  local api = state.api
  opts = opts or {}

  local sessionOptsPtr = ffi.new("OrtSessionOptions*[1]")
  check(api, api[0].CreateSessionOptions(sessionOptsPtr))
  local sessionOpts = sessionOptsPtr[0]
  local sessionPtr = ffi.new("OrtSession*[1]")

  local okCreate, createErr = pcall(function()
    local intra = opts.intra_threads
    if intra == nil then intra = 1 end
    if intra > 0 then check(api, api[0].SetIntraOpNumThreads(sessionOpts, intra)) end
    local inter = opts.inter_threads
    if inter == nil then inter = 1 end
    if inter > 0 then check(api, api[0].SetInterOpNumThreads(sessionOpts, inter)) end

    local optLevel = opts.optimization_level
    if optLevel == nil then optLevel = ORT_ENABLE_ALL end
    check(api, api[0].SetSessionGraphOptimizationLevel(sessionOpts, optLevel))

    if opts.execution_mode == "parallel" then
      check(api, api[0].SetSessionExecutionMode(sessionOpts, ORT_PARALLEL))
    end

    if bytesOrNil ~= nil then
      local len = #bytesOrNil
      local data = ffi.new("uint8_t[?]", len)
      ffi.copy(data, bytesOrNil, len)
      check(api, api[0].CreateSessionFromArray(state.env, data, len, sessionOpts, sessionPtr))
    else
      local ortPath = to_ort_path(pathOrNil)
      check(api, api[0].CreateSession(state.env, ortPath, sessionOpts, sessionPtr))
    end
  end)

  api[0].ReleaseSessionOptions(sessionOpts)
  if not okCreate then error("No se pudo cargar el modelo ONNX: " .. tostring(createErr), 0) end

  local session = sessionPtr[0]
  local okMeta, inputs, outputs = pcall(function()
    local inCount = ffi.new("size_t[1]")
    local outCount = ffi.new("size_t[1]")
    check(api, api[0].SessionGetInputCount(session, inCount))
    check(api, api[0].SessionGetOutputCount(session, outCount))
    local ins, outs = {}, {}
    for i = 0, tonumber(inCount[0]) - 1 do
      ins[#ins + 1] = read_tensor_meta(api, session, state.allocator, false, i)
    end
    for i = 0, tonumber(outCount[0]) - 1 do
      outs[#outs + 1] = read_tensor_meta(api, session, state.allocator, true, i)
    end
    return ins, outs
  end)
  if not okMeta then
    api[0].ReleaseSession(session)
    error("No se pudo inspeccionar el modelo ONNX: " .. tostring(inputs), 0)
  end

  local model = setmetatable({
    _session = session,
    inputs = inputs,
    outputs = outputs,
    input_by_name = {},
    output_by_name = {},
  }, Model)
  for _, meta in ipairs(model.inputs) do model.input_by_name[meta.name] = meta end
  for _, meta in ipairs(model.outputs) do model.output_by_name[meta.name] = meta end
  return model
end

--- Carga un modelo .onnx desde una ruta del sistema de archivos.
-- opts: { intra_threads=1, inter_threads=1, optimization_level=99,
--         execution_mode="sequential"|"parallel", library_path=... }
function M.load_model(path, opts)
  assert(type(path) == "string" and #path > 0, "load_model espera una ruta de archivo")
  local f, openErr = io.open(path, "rb")
  if not f then
    error("No se pudo abrir el modelo ONNX: " .. tostring(openErr), 2)
  end
  f:close()
  return create_session(opts, path, nil)
end

--- Carga un modelo .onnx desde una cadena con los bytes del archivo.
function M.load_model_from_bytes(bytes, opts)
  assert(type(bytes) == "string" and #bytes > 0, "load_model_from_bytes espera una cadena con el modelo")
  return create_session(opts, nil, bytes)
end

function Model:release()
  if self._session ~= nil and state.api ~= nil then
    state.api[0].ReleaseSession(self._session)
  end
  self._session = nil
end

Model.__gc = function(self)
  pcall(function() self:release() end)
end

local function round_lua_number(v)
  -- no-op: se conserva el número tal cual; existe para claridad en conversiones
  return v
end

local function prepare_spec(model, info, spec)
  if type(spec) ~= "table" then
    error("La entrada '" .. info.name .. "' debe ser una tabla { data=..., shape=... }.", 0)
  end
  local data = spec.data
  if type(data) ~= "table" then
    error("La entrada '" .. info.name .. "' requiere data como tabla plana de números.", 0)
  end

  local typeId = info.type_id
  if spec.dtype ~= nil then
    local byName = DTYPE_BY_NAME[spec.dtype]
    if not byName then error("dtype no soportado: " .. tostring(spec.dtype), 0) end
    typeId = byName
  end
  local meta = DTYPE[typeId]
  if not meta then
    error("Tipo de tensor no soportado para '" .. info.name .. "': " .. tostring(typeId), 0)
  end

  local shape = spec.shape or info.shape
  if type(shape) ~= "table" then
    error("La entrada '" .. info.name .. "' necesita una forma (shape) explícita.", 0)
  end
  local shapeLen = #shape
  local count = 1
  for i = 1, shapeLen do
    local d = shape[i]
    if type(d) ~= "number" or d < 0 or d ~= math.floor(d) then
      error("Dimensión inválida en shape de '" .. info.name .. "'.", 0)
    end
    if info.shape[i] ~= nil and info.shape[i] > 0 and info.shape[i] ~= d then
      error(string.format("La dimensión %d de '%s' debe ser %d (recibido %d).", i, info.name, info.shape[i], d), 0)
    end
    count = count * d
  end
  if #data ~= count then
    error(string.format("La entrada '%s' espera %d elementos según shape, pero data tiene %d.", info.name, count, #data), 0)
  end

  local buf = ffi.new(meta.ctype .. "[?]", count)
  if typeId == 9 then
    for i = 1, count do buf[i - 1] = data[i] and 1 or 0 end
  elseif typeId == 7 or typeId == 6 or typeId == 13 or typeId == 12 or typeId == 3 or typeId == 2 or typeId == 4 or typeId == 5 then
    for i = 1, count do buf[i - 1] = data[i] end
  else
    for i = 1, count do buf[i - 1] = round_lua_number(data[i]) end
  end

  local shapeBuf = ffi.new("int64_t[?]", math.max(shapeLen, 1))
  for i = 1, shapeLen do shapeBuf[i - 1] = shape[i] end

  local nameBuf = ffi.new("char[?]", #info.name + 1)
  ffi.copy(nameBuf, info.name, #info.name)

  return {
    info = info,
    typeId = typeId,
    meta = meta,
    shape = shape,
    shapeBuf = shapeBuf,
    shapeLen = shapeLen,
    count = count,
    buf = buf,
    nameBuf = nameBuf,
  }
end

--- Ejecuta el modelo.
-- inputs: tabla posicional ({ {data=,shape=}, ... }) o mapa por nombre.
-- Si el modelo tiene una sola entrada también se acepta { data=..., shape=... }.
function Model:run(inputs, opts)
  if self._session == nil then error("El modelo ONNX ya fue liberado.", 2) end
  if type(inputs) ~= "table" then error("run espera una tabla de entradas.", 2) end
  local api = state.api
  local nIn = #self.inputs
  local nOut = #self.outputs
  if nIn == 0 then error("El modelo no declara entradas.", 2) end

  local specs = {}
  if inputs[1] ~= nil then
    if #inputs ~= nIn then
      error(string.format("El modelo espera %d entradas posicionales y se recibieron %d.", nIn, #inputs), 2)
    end
    for i = 1, nIn do specs[i] = inputs[i] end
  elseif inputs.data ~= nil and nIn == 1 then
    specs[1] = inputs
  else
    for i = 1, nIn do
      local info = self.inputs[i]
      local spec = inputs[info.name]
      if spec == nil then error("Falta la entrada '" .. info.name .. "'.", 2) end
      specs[i] = spec
    end
  end

  local prepared = {}
  for i = 1, nIn do
    prepared[i] = prepare_spec(self, self.inputs[i], specs[i])
  end

  local inNames = ffi.new("const char*[?]", nIn)
  local inVals = ffi.new("const OrtValue*[?]", nIn)
  local inOwned = {}
  local outNames = ffi.new("const char*[?]", nOut)
  local outVals = ffi.new("OrtValue*[?]", nOut)
  local outNameBufs = {}
  for i = 1, nOut do
    local info = self.outputs[i]
    local nb = ffi.new("char[?]", #info.name + 1)
    ffi.copy(nb, info.name, #info.name)
    outNameBufs[i] = nb
    outNames[i - 1] = nb
  end

  local function cleanup()
    for i = #inOwned, 1, -1 do
      api[0].ReleaseValue(inOwned[i])
    end
    inOwned = {}
    for i = 0, nOut - 1 do
      if outVals[i] ~= nil then api[0].ReleaseValue(outVals[i]) end
    end
  end

  local ok, result = pcall(function()
    for i = 1, nIn do
      local p = prepared[i]
      inNames[i - 1] = p.nameBuf
      local valPtr = ffi.new("OrtValue*[1]")
      local byteLen = p.count * ffi.sizeof(p.meta.ctype)
      check(api, api[0].CreateTensorWithDataAsOrtValue(
        state.memoryInfo, ffi.cast("void*", p.buf), byteLen,
        p.shapeBuf, p.shapeLen, p.typeId, valPtr))
      inOwned[#inOwned + 1] = valPtr[0]
      inVals[i - 1] = valPtr[0]
    end

    check(api, api[0].Run(self._session, nil, inNames, inVals, nIn, outNames, nOut, outVals))

    local outputs = {}
    local byName = {}
    for i = 1, nOut do
      local outVal = outVals[i - 1]
      if outVal == nil then error("ONNX Runtime no devolvió la salida " .. i, 0) end
      local infoPtr = ffi.new("OrtTensorTypeAndShapeInfo*[1]")
      check(api, api[0].GetTensorTypeAndShape(outVal, infoPtr))
      local tinfo = infoPtr[0]
      local shape = {}
      local typeId, count
      local okOut, outErr = pcall(function()
        local t = ffi.new("int[1]")
        check(api, api[0].GetTensorElementType(tinfo, t))
        typeId = t[0]
        local ndim = ffi.new("size_t[1]")
        check(api, api[0].GetDimensionsCount(tinfo, ndim))
        if ndim[0] > 0 then
          local dimBuf = ffi.new("int64_t[?]", ndim[0])
          check(api, api[0].GetDimensions(tinfo, dimBuf, ndim[0]))
          for j = 0, tonumber(ndim[0]) - 1 do shape[j + 1] = tonumber(dimBuf[j]) end
        end
        local n = ffi.new("size_t[1]")
        check(api, api[0].GetTensorShapeElementCount(tinfo, n))
        count = tonumber(n[0])
      end)
      api[0].ReleaseTensorTypeAndShapeInfo(tinfo)
      if not okOut then error(outErr, 0) end

      local meta = DTYPE[typeId]
      if not meta then error("Tipo de salida ONNX no soportado: " .. tostring(typeId), 0) end
      local data = {}
      if count > 0 then
        local ptrPtr = ffi.new("void*[1]")
        check(api, api[0].GetTensorMutableData(outVal, ptrPtr))
        local ptr = ffi.cast("const " .. meta.ctype .. "*", ptrPtr[0])
        if typeId == 9 then
          for j = 0, count - 1 do data[j + 1] = ptr[j] ~= 0 end
        else
          for j = 0, count - 1 do data[j + 1] = tonumber(ptr[j]) end
        end
      end
      local out = {
        name = self.outputs[i].name,
        dtype = meta.name,
        type_id = typeId,
        shape = shape,
        data = data,
      }
      outputs[i] = out
      byName[out.name] = out
    end
    return { outputs = outputs, by_name = byName }
  end)

  cleanup()
  if not ok then error(result, 0) end
  for i = 1, #result.outputs do result[i] = result.outputs[i] end
  return result
end

--- Atajo funcional de Model:run.
function M.run(model, inputs, opts)
  return model:run(inputs, opts)
end

function M.shutdown()
  close_env()
  state.api = nil
  state.lib = nil
  state.env = nil
  state.dllPath = nil
  state.runtimeVersion = nil
  state.apiVersion = nil
end

return M
