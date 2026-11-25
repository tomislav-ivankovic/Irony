#include "./imgui/imgui.h"
#include "./imgui_test_engine/imgui_te_context.h"
#include "./imgui_test_engine/imgui_te_engine.h"
#include "./imgui_test_engine/imgui_te_exporters.h"

#include "cimgui_test_engine.h"

#include <cstddef>
#include <cstring>

static inline ImVec2 ConvertToCPP_ImVec2(const ImVec2_c& src) { return ImVec2(src.x, src.y); }

static inline ImVec2_c ConvertFromCPP_ImVec2(const ImVec2& src) { return ImVec2_c{src.x, src.y}; }

static inline ImGuiTestRef ConvertToCPP_ImGuiTestRef(const ImGuiTestRef_c& src) {
    ImGuiTestRef dest;
    dest.ID = src.ID;
    dest.Path = src.Path;
    return dest;
}

static inline ImGuiTestRef_c ConvertFromCPP_ImGuiTestRef(const ImGuiTestRef& src) {
    return ImGuiTestRef_c{src.ID, src.Path};
}

// Copied as raw memory because the C version stores the bitfields as a single unsigned int.
#define CHECK_ITEM_INFO_FIELD(field)                                                     \
    static_assert(                                                                       \
        offsetof(ImGuiTestItemInfo_c, field) == offsetof(ImGuiTestItemInfo, field),      \
        "ImGuiTestItemInfo_c." #field " offset does not match ImGuiTestItemInfo." #field \
    )
static_assert(sizeof(ImGuiTestItemInfo_c) == sizeof(ImGuiTestItemInfo), "ImGuiTestItemInfo_c size mismatch");
CHECK_ITEM_INFO_FIELD(ID);
CHECK_ITEM_INFO_FIELD(DebugLabel);
CHECK_ITEM_INFO_FIELD(Window);
CHECK_ITEM_INFO_FIELD(TimestampMain);
CHECK_ITEM_INFO_FIELD(TimestampStatus);
CHECK_ITEM_INFO_FIELD(ParentID);
CHECK_ITEM_INFO_FIELD(RectFull);
CHECK_ITEM_INFO_FIELD(RectClipped);
CHECK_ITEM_INFO_FIELD(ItemFlags);
CHECK_ITEM_INFO_FIELD(StatusFlags);
#undef CHECK_ITEM_INFO_FIELD

static inline ImGuiTestItemInfo_c ConvertFromCPP_ImGuiTestItemInfo(const ImGuiTestItemInfo& src) {
    ImGuiTestItemInfo_c dest;
    std::memcpy(&dest, &src, sizeof(dest));
    return dest;
}

CIMGUI_API void teItemAdd(ImGuiContext* ui_ctx, ImGuiID id, const ImRect* bb, const ImGuiLastItemData* item_data) {
    return ImGuiTestEngineHook_ItemAdd(ui_ctx, id, *bb, item_data);
}

CIMGUI_API void teItemInfo(ImGuiContext* ui_ctx, ImGuiID id, const char* label, ImGuiItemStatusFlags flags) {
    return ImGuiTestEngineHook_ItemInfo(ui_ctx, id, label, flags);
}

CIMGUI_API void teLog(ImGuiContext* ui_ctx, const char* message) {
    return ImGuiTestEngineHook_Log(ui_ctx, "%s", message);
}

CIMGUI_API const char* teFindItemDebugLabel(ImGuiContext* ui_ctx, ImGuiID id) {
    return ImGuiTestEngine_FindItemDebugLabel(ui_ctx, id);
}

CIMGUI_API bool
teCheck(const char* file, const char* func, int line, ImGuiTestCheckFlags flags, bool result, const char* expr) {
    return ImGuiTestEngine_Check(file, func, line, flags, result, expr);
}

CIMGUI_API bool teCheckStrOp(
    const char* file,
    const char* func,
    int line,
    ImGuiTestCheckFlags flags,
    const char* op,
    const char* lhs_var,
    const char* lhs_value,
    const char* rhs_var,
    const char* rhs_value,
    bool* out_result
) {
    return ImGuiTestEngine_CheckOpStr(file, func, line, flags, op, lhs_var, lhs_value, rhs_var, rhs_value, out_result);
}

CIMGUI_API bool teError(const char* file, const char* func, int line, ImGuiTestCheckFlags flags, const char* message) {
    return ImGuiTestEngine_Error(file, func, line, flags, "%s", message);
}

CIMGUI_API void teAssertLog(const char* expr, const char* file, const char* function, int line) {
    return ImGuiTestEngine_AssertLog(expr, file, function, line);
}

CIMGUI_API ImGuiTextBuffer* teGetTempStringBuilder() { return ImGuiTestEngine_GetTempStringBuilder(); }

CIMGUI_API ImGuiTestEngine* teCreateContext() { return ImGuiTestEngine_CreateContext(); }

CIMGUI_API void teDestroyContext(ImGuiTestEngine* engine) { return ImGuiTestEngine_DestroyContext(engine); }

CIMGUI_API void teStart(ImGuiTestEngine* engine, ImGuiContext* ui_ctx) { return ImGuiTestEngine_Start(engine, ui_ctx); }

CIMGUI_API void teStop(ImGuiTestEngine* engine) { return ImGuiTestEngine_Stop(engine); }

CIMGUI_API void tePreSwap(ImGuiTestEngine* engine) { return ImGuiTestEngine_PreSwap(engine); }

CIMGUI_API void tePostSwap(ImGuiTestEngine* engine) { return ImGuiTestEngine_PostSwap(engine); }

CIMGUI_API ImGuiTestEngineIO* teGetIO(ImGuiTestEngine* engine) { return &ImGuiTestEngine_GetIO(engine); }

CIMGUI_API ImGuiTest*
teRegisterTest(ImGuiTestEngine* engine, const char* category, const char* name, const char* src_file, int src_line) {
    return ImGuiTestEngine_RegisterTest(engine, category, name, src_file, src_line);
}

CIMGUI_API void teUnregisterTest(ImGuiTestEngine* engine, ImGuiTest* test) {
    return ImGuiTestEngine_UnregisterTest(engine, test);
}

CIMGUI_API void teUnregisterAllTests(ImGuiTestEngine* engine) { return ImGuiTestEngine_UnregisterAllTests(engine); }

CIMGUI_API void teQueueTest(ImGuiTestEngine* engine, ImGuiTest* test, ImGuiTestRunFlags run_flags) {
    return ImGuiTestEngine_QueueTest(engine, test, run_flags);
}

CIMGUI_API void
teQueueTests(ImGuiTestEngine* engine, ImGuiTestGroup group, const char* filter, ImGuiTestRunFlags run_flags) {
    return ImGuiTestEngine_QueueTests(engine, group, filter, run_flags);
}

CIMGUI_API bool teTryAbortEngine(ImGuiTestEngine* engine) { return ImGuiTestEngine_TryAbortEngine(engine); }

CIMGUI_API void teAbortCurrentTest(ImGuiTestEngine* engine) { return ImGuiTestEngine_AbortCurrentTest(engine); }

CIMGUI_API ImGuiTest* teFindTestByName(ImGuiTestEngine* engine, const char* category, const char* name) {
    return ImGuiTestEngine_FindTestByName(engine, category, name);
}

CIMGUI_API bool teIsTestQueueEmpty(ImGuiTestEngine* engine) { return ImGuiTestEngine_IsTestQueueEmpty(engine); }

CIMGUI_API bool teIsUsingSimulatedInputs(ImGuiTestEngine* engine) {
    return ImGuiTestEngine_IsUsingSimulatedInputs(engine);
}

CIMGUI_API void teGetResultSummary(ImGuiTestEngine* engine, ImGuiTestEngineResultSummary* out_results) {
    return ImGuiTestEngine_GetResultSummary(engine, out_results);
}

CIMGUI_API void teGetTestList(ImGuiTestEngine* engine, ImVector_ImGuiTestPtr* out_tests) {
    return ImGuiTestEngine_GetTestList(engine, out_tests);
}

CIMGUI_API void teGetTestQueue(ImGuiTestEngine* engine, ImVector_ImGuiTestRunTask* out_tests) {
    return ImGuiTestEngine_GetTestQueue(engine, out_tests);
}

CIMGUI_API void teInstallDefaultCrashHandler() { return ImGuiTestEngine_InstallDefaultCrashHandler(); }

CIMGUI_API void teCrashHandler() { return ImGuiTestEngine_CrashHandler(); }

CIMGUI_API void tePrintResultSummary(ImGuiTestEngine* engine) { return ImGuiTestEngine_PrintResultSummary(engine); }

CIMGUI_API void teExport(ImGuiTestEngine* engine) { return ImGuiTestEngine_Export(engine); }

CIMGUI_API void teExportEx(ImGuiTestEngine* engine, ImGuiTestEngineExportFormat format, const char* filename) {
    return ImGuiTestEngine_ExportEx(engine, format, filename);
}

CIMGUI_API ImGuiTestEngineIO* ImGuiTestEngineIO_ImGuiTestEngineIO(void) { return IM_NEW(ImGuiTestEngineIO)(); }

CIMGUI_API void ImGuiTestEngineIO_destroy(ImGuiTestEngineIO* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTestItemInfo* ImGuiTestItemInfo_ImGuiTestItemInfo(void) { return IM_NEW(ImGuiTestItemInfo)(); }

CIMGUI_API void ImGuiTestItemInfo_destroy(ImGuiTestItemInfo* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTestItemList* ImGuiTestItemList_ImGuiTestItemList(void) { return IM_NEW(ImGuiTestItemList)(); }

CIMGUI_API void ImGuiTestItemList_destroy(ImGuiTestItemList* self) { IM_DELETE(self); }

CIMGUI_API void ImGuiTestItemList_Clear(ImGuiTestItemList* self) { return self->Clear(); }

CIMGUI_API void ImGuiTestItemList_Reserve(ImGuiTestItemList* self, int capacity) { return self->Reserve(capacity); }

CIMGUI_API int ImGuiTestItemList_GetSize(const ImGuiTestItemList* self) { return self->GetSize(); }

CIMGUI_API const ImGuiTestItemInfo* ImGuiTestItemList_GetByIndex(ImGuiTestItemList* self, int n) {
    return self->GetByIndex(n);
}

CIMGUI_API const ImGuiTestItemInfo* ImGuiTestItemList_GetByID(ImGuiTestItemList* self, ImGuiID id) {
    return self->GetByID(id);
}

CIMGUI_API size_t ImGuiTestItemList_size(const ImGuiTestItemList* self) { return self->size(); }

CIMGUI_API const ImGuiTestItemInfo* ImGuiTestItemList_begin(const ImGuiTestItemList* self) { return self->begin(); }

CIMGUI_API const ImGuiTestItemInfo* ImGuiTestItemList_end(const ImGuiTestItemList* self) { return self->end(); }

CIMGUI_API const ImGuiTestItemInfo* ImGuiTestItemList_at(ImGuiTestItemList* self, size_t n) { return (*self)[n]; }

CIMGUI_API ImGuiTestLogLineInfo* ImGuiTestLogLineInfo_ImGuiTestLogLineInfo(void) {
    return IM_NEW(ImGuiTestLogLineInfo)();
}

CIMGUI_API void ImGuiTestLogLineInfo_destroy(ImGuiTestLogLineInfo* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTestLog* ImGuiTestLog_ImGuiTestLog(void) { return IM_NEW(ImGuiTestLog)(); }

CIMGUI_API void ImGuiTestLog_destroy(ImGuiTestLog* self) { IM_DELETE(self); }

CIMGUI_API bool ImGuiTestLog_IsEmpty(const ImGuiTestLog* self) { return self->IsEmpty(); }

CIMGUI_API void ImGuiTestLog_Clear(ImGuiTestLog* self) { return self->Clear(); };

CIMGUI_API int ImGuiTestLog_ExtractLinesForVerboseLevels(
    ImGuiTestLog* self,
    ImGuiTestVerboseLevel level_min,
    ImGuiTestVerboseLevel level_max,
    ImGuiTextBuffer* out_buffer
) {
    return self->ExtractLinesForVerboseLevels(level_min, level_max, out_buffer);
}

CIMGUI_API void ImGuiTestLog_UpdateLineOffsets(
    ImGuiTestLog* self,
    ImGuiTestEngineIO* engine_io,
    ImGuiTestVerboseLevel level,
    const char* start
) {
    return self->UpdateLineOffsets(engine_io, level, start);
}

CIMGUI_API ImGuiTestOutput* ImGuiTestOutput_ImGuiTestOutput(void) { return IM_NEW(ImGuiTestOutput)(); }

CIMGUI_API void ImGuiTestOutput_destroy(ImGuiTestOutput* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTest* ImGuiTest_ImGuiTest(void) { return IM_NEW(ImGuiTest)(); }

CIMGUI_API void ImGuiTest_destroy(ImGuiTest* self) { IM_DELETE(self); }

CIMGUI_API void ImGuiTest_SetOwnedName(ImGuiTest* self, const char* name) { self->SetOwnedName(name); };

// Skipped ImGuiTest_SetVarsDataType because it uses templates.

CIMGUI_API ImGuiTestRunTask* ImGuiTestRunTask_ImGuiTestRunTask(void) { return IM_NEW(ImGuiTestRunTask)(); }

CIMGUI_API void ImGuiTestRunTask_destroy(ImGuiTestRunTask* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTestRef* ImGuiTestRef_ImGuiTestRef(void) { return IM_NEW(ImGuiTestRef)(); }

CIMGUI_API ImGuiTestRef* ImGuiTestRef_ImGuiTestRef1(ImGuiID id) { return IM_NEW(ImGuiTestRef)(id); }

CIMGUI_API ImGuiTestRef* ImGuiTestRef_ImGuiTestRef2(const char* path) { return IM_NEW(ImGuiTestRef)(path); }

CIMGUI_API void ImGuiTestRef_destroy(ImGuiTestRef* self) { IM_DELETE(self); }

CIMGUI_API bool ImGuiTestRef_IsEmpty(const ImGuiTestRef* self) { return self->IsEmpty(); }

CIMGUI_API ImGuiTestRefDesc* ImGuiTestRefDesc_ImGuiTestRefDesc1(const ImGuiTestRef* ref) {
    return IM_NEW(ImGuiTestRefDesc)(*ref);
}

CIMGUI_API ImGuiTestRefDesc* ImGuiTestRefDesc2(const ImGuiTestRef* ref, const ImGuiTestItemInfo* item) {
    return IM_NEW(ImGuiTestRefDesc)(*ref, *item);
}

CIMGUI_API void ImGuiTestRefDesc_destroy(ImGuiTestRefDesc* self) { IM_DELETE(self); }

CIMGUI_API const char* ImGuiTestRefDesc_c_str(ImGuiTestRefDesc* self) { return self->c_str(); }

CIMGUI_API ImGuiTestActionFilter* ImGuiTestActionFilter_ImGuiTestActionFilter(void) {
    return IM_NEW(ImGuiTestActionFilter)();
}

CIMGUI_API void ImGuiTestActionFilter_destroy(ImGuiTestActionFilter* self) { IM_DELETE(self); }

CIMGUI_API ImGuiTestGenericItemStatus* ImGuiTestGenericItemStatus_ImGuiTestGenericItemStatus(void) {
    return IM_NEW(ImGuiTestGenericItemStatus)();
}

CIMGUI_API void ImGuiTestGenericItemStatus_destroy(ImGuiTestGenericItemStatus* self) { IM_DELETE(self); }

CIMGUI_API void ImGuiTestGenericItemStatus_Clear(ImGuiTestGenericItemStatus* self) { return self->Clear(); }

CIMGUI_API void ImGuiTestGenericItemStatus_QuerySet(ImGuiTestGenericItemStatus* self, bool ret_val) {
    return self->QuerySet(ret_val);
}

CIMGUI_API void ImGuiTestGenericItemStatus_QueryInc(ImGuiTestGenericItemStatus* self, bool ret_val) {
    return self->QueryInc(ret_val);
}

CIMGUI_API void ImGuiTestGenericItemStatus_Draw(ImGuiTestGenericItemStatus* self) { return self->Draw(); }

CIMGUI_API ImGuiTestGenericVars* ImGuiTestGenericVars_ImGuiTestGenericVars(void) {
    return IM_NEW(ImGuiTestGenericVars)();
}

CIMGUI_API void ImGuiTestGenericVars_destroy(ImGuiTestGenericVars* self) { IM_DELETE(self); }

CIMGUI_API void ImGuiTestGenericVars_Clear(ImGuiTestGenericVars* self) { return self->Clear(); }

CIMGUI_API ImGuiTestContext* ImGuiTestContext_ImGuiTestContext(void) { return IM_NEW(ImGuiTestContext)(); }

CIMGUI_API void ImGuiTestContext_destroy(ImGuiTestContext* self) { IM_DELETE(self); }

CIMGUI_API void ImGuiTestContext_Finish(ImGuiTestContext* self, ImGuiTestStatus status) {
    return self->Finish(status);
}

CIMGUI_API ImGuiTestStatus
ImGuiTestContext_RunChildTest(ImGuiTestContext* self, const char* test_name, ImGuiTestRunFlags flags) {
    return self->RunChildTest(test_name, flags);
}

// Skipped ImGuiTestStatus_GetVars because it uses templates.

CIMGUI_API bool ImGuiTestContext_IsError(const ImGuiTestContext* self) { return self->IsError(); }

CIMGUI_API bool ImGuiTestContext_IsWarmUpGuiFrame(const ImGuiTestContext* self) { return self->IsWarmUpGuiFrame(); }

CIMGUI_API bool ImGuiTestContext_IsFirstGuiFrame(const ImGuiTestContext* self) { return self->IsFirstGuiFrame(); }

CIMGUI_API bool ImGuiTestContext_IsFirstTestFrame(const ImGuiTestContext* self) { return self->IsFirstTestFrame(); }

CIMGUI_API bool ImGuiTestContext_IsGuiFuncOnly(const ImGuiTestContext* self) { return self->IsGuiFuncOnly(); }

CIMGUI_API bool ImGuiTestContext_SuspendTestFunc(ImGuiTestContext* self, const char* file, int line) {
    return self->SuspendTestFunc(file, line);
}

CIMGUI_API void ImGuiTestContext_LogEx(
    ImGuiTestContext* self,
    ImGuiTestVerboseLevel level,
    ImGuiTestLogFlags flags,
    const char* fmt,
    ...
) {
    va_list args;
    va_start(args, fmt);
    self->LogExV(level, flags, fmt, args);
    va_end(args);
}

CIMGUI_API void ImGuiTestContext_LogExV(
    ImGuiTestContext* self,
    ImGuiTestVerboseLevel level,
    ImGuiTestLogFlags flags,
    const char* fmt,
    va_list args
) {
    return self->LogExV(level, flags, fmt, args);
}

CIMGUI_API void ImGuiTestContext_LogToTTY(
    ImGuiTestContext* self,
    ImGuiTestVerboseLevel level,
    const char* message,
    const char* message_end
) {
    return self->LogToTTY(level, message, message_end);
}

CIMGUI_API void
ImGuiTestContext_LogToDebugger(ImGuiTestContext* self, ImGuiTestVerboseLevel level, const char* message) {
    return self->LogToDebugger(level, message);
}

CIMGUI_API void ImGuiTestContext_LogDebug(ImGuiTestContext* self, const char* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    self->LogExV(ImGuiTestVerboseLevel_Debug, ImGuiTestLogFlags_None, fmt, args);
    va_end(args);
}

CIMGUI_API void ImGuiTestContext_LogInfo(ImGuiTestContext* self, const char* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    self->LogExV(ImGuiTestVerboseLevel_Info, ImGuiTestLogFlags_None, fmt, args);
    va_end(args);
}

CIMGUI_API void ImGuiTestContext_LogWarning(ImGuiTestContext* self, const char* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    self->LogExV(ImGuiTestVerboseLevel_Warning, ImGuiTestLogFlags_None, fmt, args);
    va_end(args);
}

CIMGUI_API void ImGuiTestContext_LogError(ImGuiTestContext* self, const char* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    self->LogExV(ImGuiTestVerboseLevel_Error, ImGuiTestLogFlags_None, fmt, args);
    va_end(args);
}

CIMGUI_API void ImGuiTestContext_LogBasicUiState(ImGuiTestContext* self) { return self->LogBasicUiState(); };

CIMGUI_API void ImGuiTestContext_LogItemList(ImGuiTestContext* self, ImGuiTestItemList* list) {
    return self->LogItemList(list);
}

CIMGUI_API void ImGuiTestContext_Yield(ImGuiTestContext* self, int count) { return self->Yield(count); }

CIMGUI_API void ImGuiTestContext_Sleep(ImGuiTestContext* self, float time_in_second) {
    return self->Sleep(time_in_second);
}

CIMGUI_API void ImGuiTestContext_SleepShort(ImGuiTestContext* self) { return self->SleepShort(); }

CIMGUI_API void ImGuiTestContext_SleepStandard(ImGuiTestContext* self) { return self->SleepStandard(); }

CIMGUI_API void ImGuiTestContext_SleepNoSkip(ImGuiTestContext* self, float time_in_second, float framestep_in_second) {
    return self->SleepNoSkip(time_in_second, framestep_in_second);
}

CIMGUI_API void ImGuiTestContext_SetRef1(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->SetRef(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_SetRef2(ImGuiTestContext* self, ImGuiWindow* window) { return self->SetRef(window); }

CIMGUI_API ImGuiTestRef_c ImGuiTestContext_GetRef(ImGuiTestContext* self) {
    return ConvertFromCPP_ImGuiTestRef(self->GetRef());
}

CIMGUI_API ImGuiTestItemInfo_c
ImGuiTestContext_WindowInfo(ImGuiTestContext* self, ImGuiTestRef_c window_ref, ImGuiTestOpFlags flags) {
    return ConvertFromCPP_ImGuiTestItemInfo(self->WindowInfo(ConvertToCPP_ImGuiTestRef(window_ref), flags));
}

CIMGUI_API void ImGuiTestContext_WindowClose(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->WindowClose(ConvertToCPP_ImGuiTestRef(window_ref));
}

CIMGUI_API void ImGuiTestContext_WindowCollapse(ImGuiTestContext* self, ImGuiTestRef_c window_ref, bool collapsed) {
    return self->WindowCollapse(ConvertToCPP_ImGuiTestRef(window_ref), collapsed);
}

CIMGUI_API void
ImGuiTestContext_WindowFocus(ImGuiTestContext* self, ImGuiTestRef_c window_ref, ImGuiTestOpFlags flags) {
    return self->WindowFocus(ConvertToCPP_ImGuiTestRef(window_ref), flags);
}

CIMGUI_API void
ImGuiTestContext_WindowBringToFront(ImGuiTestContext* self, ImGuiTestRef_c window_ref, ImGuiTestOpFlags flags) {
    return self->WindowBringToFront(ConvertToCPP_ImGuiTestRef(window_ref), flags);
}

CIMGUI_API void ImGuiTestContext_WindowMove(
    ImGuiTestContext* self,
    ImGuiTestRef_c window_ref,
    ImVec2_c pos,
    ImVec2_c pivot,
    ImGuiTestOpFlags flags
) {
    return self->WindowMove(
        ConvertToCPP_ImGuiTestRef(window_ref),
        ConvertToCPP_ImVec2(pos),
        ConvertToCPP_ImVec2(pivot),
        flags
    );
}

CIMGUI_API void ImGuiTestContext_WindowResize(ImGuiTestContext* self, ImGuiTestRef_c window_ref, ImVec2_c sz) {
    return self->WindowResize(ConvertToCPP_ImGuiTestRef(window_ref), ConvertToCPP_ImVec2(sz));
}

CIMGUI_API bool ImGuiTestContext_WindowTeleportToMakePosVisible(
    ImGuiTestContext* self,
    ImGuiTestRef_c window_ref,
    ImVec2_c pos_in_window
) {
    return self->WindowTeleportToMakePosVisible(
        ConvertToCPP_ImGuiTestRef(window_ref),
        ConvertToCPP_ImVec2(pos_in_window)
    );
}

CIMGUI_API ImGuiWindow* ImGuiTestContext_GetWindowByRef(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->GetWindowByRef(ConvertToCPP_ImGuiTestRef(window_ref));
}

CIMGUI_API void ImGuiTestContext_PopupCloseOne(ImGuiTestContext* self) { return self->PopupCloseOne(); }

CIMGUI_API void ImGuiTestContext_PopupCloseAll(ImGuiTestContext* self) { return self->PopupCloseAll(); }

CIMGUI_API ImGuiID ImGuiTestContext_PopupGetWindowID(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->PopupGetWindowID(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API ImGuiID ImGuiTestContext_GetID(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->GetID(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API ImGuiID ImGuiTestContext_GetID2(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestRef_c seed_ref) {
    return self->GetID(ConvertToCPP_ImGuiTestRef(ref), ConvertToCPP_ImGuiTestRef(seed_ref));
}

CIMGUI_API ImVec2_c ImGuiTestContext_GetPosOnVoid(ImGuiTestContext* self, ImGuiViewport* viewport) {
    return ConvertFromCPP_ImVec2(self->GetPosOnVoid(viewport));
}

CIMGUI_API ImVec2_c ImGuiTestContext_GetWindowTitlebarPoint(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return ConvertFromCPP_ImVec2(self->GetWindowTitlebarPoint(ConvertToCPP_ImGuiTestRef(window_ref)));
}

CIMGUI_API ImVec2_c ImGuiTestContext_GetMainMonitorWorkPos(ImGuiTestContext* self) {
    return ConvertFromCPP_ImVec2(self->GetMainMonitorWorkPos());
}

CIMGUI_API ImVec2_c ImGuiTestContext_GetMainMonitorWorkSize(ImGuiTestContext* self) {
    return ConvertFromCPP_ImVec2(self->GetMainMonitorWorkSize());
}

CIMGUI_API void ImGuiTestContext_CaptureReset(ImGuiTestContext* self) { return self->CaptureReset(); }

CIMGUI_API void ImGuiTestContext_CaptureSetExtension(ImGuiTestContext* self, const char* ext) {
    return self->CaptureSetExtension(ext);
}

CIMGUI_API bool ImGuiTestContext_CaptureAddWindow(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->CaptureAddWindow(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void
ImGuiTestContext_CaptureScreenshotWindow(ImGuiTestContext* self, ImGuiTestRef_c ref, int capture_flags) {
    return self->CaptureScreenshotWindow(ConvertToCPP_ImGuiTestRef(ref), capture_flags);
}

CIMGUI_API bool ImGuiTestContext_CaptureScreenshot(ImGuiTestContext* self, int capture_flags) {
    return self->CaptureScreenshot(capture_flags);
}

CIMGUI_API bool ImGuiTestContext_CaptureBeginVideo(ImGuiTestContext* self) { return self->CaptureBeginVideo(); }

CIMGUI_API bool ImGuiTestContext_CaptureEndVideo(ImGuiTestContext* self) { return self->CaptureEndVideo(); }

CIMGUI_API void ImGuiTestContext_MouseMove(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->MouseMove(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_MouseMoveToPos(ImGuiTestContext* self, ImVec2_c pos) {
    return self->MouseMoveToPos(ConvertToCPP_ImVec2(pos));
}

CIMGUI_API void ImGuiTestContext_MouseTeleportToPos(ImGuiTestContext* self, ImVec2_c pos, ImGuiTestOpFlags flags) {
    return self->MouseTeleportToPos(ConvertToCPP_ImVec2(pos), flags);
}

CIMGUI_API void ImGuiTestContext_MouseClick(ImGuiTestContext* self, ImGuiMouseButton button) {
    return self->MouseClick(button);
}

CIMGUI_API void ImGuiTestContext_MouseClickMulti(ImGuiTestContext* self, ImGuiMouseButton button, int count) {
    return self->MouseClickMulti(button, count);
}

CIMGUI_API void ImGuiTestContext_MouseDoubleClick(ImGuiTestContext* self, ImGuiMouseButton button) {
    return self->MouseDoubleClick(button);
}

CIMGUI_API void ImGuiTestContext_MouseDown(ImGuiTestContext* self, ImGuiMouseButton button) {
    return self->MouseDown(button);
}

CIMGUI_API void ImGuiTestContext_MouseUp(ImGuiTestContext* self, ImGuiMouseButton button) {
    return self->MouseUp(button);
}

CIMGUI_API void ImGuiTestContext_MouseLiftDragThreshold(ImGuiTestContext* self, ImGuiMouseButton button) {
    return self->MouseLiftDragThreshold(button);
}

CIMGUI_API void ImGuiTestContext_MouseDragWithDelta(ImGuiTestContext* self, ImVec2_c delta, ImGuiMouseButton button) {
    return self->MouseDragWithDelta(ConvertToCPP_ImVec2(delta), button);
}

CIMGUI_API void ImGuiTestContext_MouseWheel(ImGuiTestContext* self, ImVec2_c delta) {
    return self->MouseWheel(ConvertToCPP_ImVec2(delta));
}

CIMGUI_API void ImGuiTestContext_MouseWheelX(ImGuiTestContext* self, float dx) { return self->MouseWheelX(dx); }

CIMGUI_API void ImGuiTestContext_MouseWheelY(ImGuiTestContext* self, float dy) { return self->MouseWheelY(dy); }

CIMGUI_API void ImGuiTestContext_MouseMoveToVoid(ImGuiTestContext* self, ImGuiViewport* viewport) {
    return self->MouseMoveToVoid(viewport);
}

CIMGUI_API void
ImGuiTestContext_MouseClickOnVoid(ImGuiTestContext* self, ImGuiMouseButton button, ImGuiViewport* viewport) {
    return self->MouseClickOnVoid(button, viewport);
}

CIMGUI_API ImGuiWindow* ImGuiTestContext_FindHoveredWindowAtPos(ImGuiTestContext* self, const ImVec2* pos) {
    return self->FindHoveredWindowAtPos(*pos);
}

CIMGUI_API bool
ImGuiTestContext_FindExistingVoidPosOnViewport(ImGuiTestContext* self, ImGuiViewport* viewport, ImVec2* out) {
    return self->FindExistingVoidPosOnViewport(viewport, out);
}

CIMGUI_API void ImGuiTestContext_MouseSetViewport(ImGuiTestContext* self, ImGuiWindow* window) {
    return self->MouseSetViewport(window);
}

CIMGUI_API void ImGuiTestContext_MouseSetViewportID(ImGuiTestContext* self, ImGuiID viewport_id) {
    return self->MouseSetViewportID(viewport_id);
}

CIMGUI_API void ImGuiTestContext_KeyDown(ImGuiTestContext* self, ImGuiKeyChord key_chord) {
    return self->KeyDown(key_chord);
}

CIMGUI_API void ImGuiTestContext_KeyUp(ImGuiTestContext* self, ImGuiKeyChord key_chord) {
    return self->KeyUp(key_chord);
}

CIMGUI_API void ImGuiTestContext_KeyPress(ImGuiTestContext* self, ImGuiKeyChord key_chord, int count) {
    return self->KeyPress(key_chord, count);
}

CIMGUI_API void ImGuiTestContext_KeyHold(ImGuiTestContext* self, ImGuiKeyChord key_chord, float time) {
    return self->KeyHold(key_chord, time);
}

CIMGUI_API void ImGuiTestContext_KeySetEx(ImGuiTestContext* self, ImGuiKeyChord key_chord, bool is_down, float time) {
    return self->KeySetEx(key_chord, is_down, time);
}

CIMGUI_API void ImGuiTestContext_KeyChars(ImGuiTestContext* self, const char* chars) { return self->KeyChars(chars); }

CIMGUI_API void ImGuiTestContext_KeyCharsAppend(ImGuiTestContext* self, const char* chars) {
    return self->KeyCharsAppend(chars);
}

CIMGUI_API void ImGuiTestContext_KeyCharsAppendEnter(ImGuiTestContext* self, const char* chars) {
    return self->KeyCharsAppendEnter(chars);
}

CIMGUI_API void ImGuiTestContext_KeyCharsReplace(ImGuiTestContext* self, const char* chars) {
    return self->KeyCharsReplace(chars);
}

CIMGUI_API void ImGuiTestContext_KeyCharsReplaceEnter(ImGuiTestContext* self, const char* chars) {
    return self->KeyCharsReplaceEnter(chars);
}

CIMGUI_API void ImGuiTestContext_SetInputMode(ImGuiTestContext* self, ImGuiInputSource input_mode) {
    return self->SetInputMode(input_mode);
}

CIMGUI_API void ImGuiTestContext_NavMoveTo(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->NavMoveTo(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_NavActivate(ImGuiTestContext* self) { return self->NavActivate(); }

CIMGUI_API void ImGuiTestContext_NavInput(ImGuiTestContext* self) { return self->NavInput(); }

CIMGUI_API void ImGuiTestContext_ScrollTo(
    ImGuiTestContext* self,
    ImGuiTestRef_c ref,
    ImGuiAxis axis,
    float scroll_v,
    ImGuiTestOpFlags flags
) {
    return self->ScrollTo(ConvertToCPP_ImGuiTestRef(ref), axis, scroll_v, flags);
}

CIMGUI_API void ImGuiTestContext_ScrollToX(ImGuiTestContext* self, ImGuiTestRef_c ref, float scroll_x) {
    return self->ScrollToX(ConvertToCPP_ImGuiTestRef(ref), scroll_x);
}

CIMGUI_API void ImGuiTestContext_ScrollToY(ImGuiTestContext* self, ImGuiTestRef_c ref, float scroll_y) {
    return self->ScrollToY(ConvertToCPP_ImGuiTestRef(ref), scroll_y);
}

CIMGUI_API void ImGuiTestContext_ScrollToTop(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ScrollToTop(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_ScrollToBottom(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ScrollToBottom(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void
ImGuiTestContext_ScrollToItem(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiAxis axis, ImGuiTestOpFlags flags) {
    return self->ScrollToItem(ConvertToCPP_ImGuiTestRef(ref), axis, flags);
}

CIMGUI_API void ImGuiTestContext_ScrollToItemX(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ScrollToItemX(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_ScrollToItemY(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ScrollToItemY(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_ScrollToTabItem(ImGuiTestContext* self, ImGuiTabBar* tab_bar, ImGuiID tab_id) {
    return self->ScrollToTabItem(tab_bar, tab_id);
}

CIMGUI_API ImGuiTestItemInfo_c
ImGuiTestContext_ItemInfo(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return ConvertFromCPP_ImGuiTestItemInfo(self->ItemInfo(ConvertToCPP_ImGuiTestRef(ref), flags));
}

CIMGUI_API ImGuiTestItemInfo_c
ImGuiTestContext_ItemInfoOpenFullPath(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return ConvertFromCPP_ImGuiTestItemInfo(self->ItemInfoOpenFullPath(ConvertToCPP_ImGuiTestRef(ref), flags));
}

CIMGUI_API ImGuiID ImGuiTestContext_ItemInfoHandleWildcardSearch(
    ImGuiTestContext* self,
    const char* wildcard_prefix_start,
    const char* wildcard_prefix_end,
    const char* wildcard_suffix_start
) {
    return self->ItemInfoHandleWildcardSearch(wildcard_prefix_start, wildcard_prefix_end, wildcard_suffix_start);
}

CIMGUI_API ImGuiTestItemInfo_c ImGuiTestContext_ItemInfoNull(ImGuiTestContext* self) {
    return ConvertFromCPP_ImGuiTestItemInfo(self->ItemInfoNull());
}

CIMGUI_API void
ImGuiTestContext_GatherItems(ImGuiTestContext* self, ImGuiTestItemList* out_list, ImGuiTestRef_c parent, int depth) {
    return self->GatherItems(out_list, ConvertToCPP_ImGuiTestRef(parent), depth);
}

CIMGUI_API void ImGuiTestContext_ItemAction(
    ImGuiTestContext* self,
    ImGuiTestAction action,
    ImGuiTestRef_c ref,
    ImGuiTestOpFlags flags,
    void* action_arg
) {
    return self->ItemAction(action, ConvertToCPP_ImGuiTestRef(ref), flags, action_arg);
}

CIMGUI_API void ImGuiTestContext_ItemClick(
    ImGuiTestContext* self,
    ImGuiTestRef_c ref,
    ImGuiMouseButton button,
    ImGuiTestOpFlags flags
) {
    return self->ItemClick(ConvertToCPP_ImGuiTestRef(ref), button, flags);
}

CIMGUI_API void ImGuiTestContext_ItemDoubleClick(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemDoubleClick(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemCheck(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemCheck(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemUncheck(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemUncheck(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemOpen(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemOpen(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemClose(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemClose(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemInput(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemInput(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemNavActivate(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemNavActivate(ConvertToCPP_ImGuiTestRef(ref), flags);
}

// Not implemented in imgui_te_context.cpp
// CIMGUI_API bool ImGuiTestContext_ItemOpenFullPath(ImGuiTestContext* self, ImGuiTestRef_c ref) {
//     return self->ItemOpenFullPath(ConvertToCPP_ImGuiTestRef(ref));
// }

CIMGUI_API void ImGuiTestContext_ItemActionAll(
    ImGuiTestContext* self,
    ImGuiTestAction action,
    ImGuiTestRef_c ref_parent,
    const ImGuiTestActionFilter* filter
) {
    return self->ItemActionAll(action, ConvertToCPP_ImGuiTestRef(ref_parent), filter);
}

CIMGUI_API void ImGuiTestContext_ItemOpenAll(ImGuiTestContext* self, ImGuiTestRef_c ref_parent, int depth, int passes) {
    return self->ItemOpenAll(ConvertToCPP_ImGuiTestRef(ref_parent), depth, passes);
}

CIMGUI_API void
ImGuiTestContext_ItemCloseAll(ImGuiTestContext* self, ImGuiTestRef_c ref_parent, int depth, int passes) {
    return self->ItemCloseAll(ConvertToCPP_ImGuiTestRef(ref_parent), depth, passes);
}

CIMGUI_API void ImGuiTestContext_ItemInputValueInt(ImGuiTestContext* self, ImGuiTestRef_c ref, int v) {
    return self->ItemInputValue(ConvertToCPP_ImGuiTestRef(ref), v);
}

CIMGUI_API void ImGuiTestContext_ItemInputValueFloat(ImGuiTestContext* self, ImGuiTestRef_c ref, float f) {
    return self->ItemInputValue(ConvertToCPP_ImGuiTestRef(ref), f);
}

CIMGUI_API void ImGuiTestContext_ItemInputValueStr(ImGuiTestContext* self, ImGuiTestRef_c ref, const char* str) {
    return self->ItemInputValue(ConvertToCPP_ImGuiTestRef(ref), str);
}

CIMGUI_API int ImGuiTestContext_ItemReadAsInt(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemReadAsInt(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API float ImGuiTestContext_ItemReadAsFloat(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemReadAsFloat(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API bool ImGuiTestContext_ItemReadAsScalar(
    ImGuiTestContext* self,
    ImGuiTestRef_c ref,
    ImGuiDataType data_type,
    void* out_data,
    ImGuiTestOpFlags flags
) {
    return self->ItemReadAsScalar(ConvertToCPP_ImGuiTestRef(ref), data_type, out_data, flags);
}

CIMGUI_API const char* ImGuiTestContext_ItemReadAsString(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemReadAsString(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API size_t
ImGuiTestContext_ItemReadAsStringBuff(ImGuiTestContext* self, ImGuiTestRef_c ref, char* out_buf, size_t out_buf_size) {
    return self->ItemReadAsString(ConvertToCPP_ImGuiTestRef(ref), out_buf, out_buf_size);
}

CIMGUI_API bool ImGuiTestContext_ItemExists(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemExists(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API bool ImGuiTestContext_ItemIsChecked(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemIsChecked(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API bool ImGuiTestContext_ItemIsOpened(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemIsOpened(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API bool ImGuiTestContext_ItemIsVisible(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ItemIsVisible(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_ItemMakeVisible(ImGuiTestContext* self, ImGuiTestRef_c ref, ImGuiTestOpFlags flags) {
    return self->ItemMakeVisible(ConvertToCPP_ImGuiTestRef(ref), flags);
}

CIMGUI_API void ImGuiTestContext_ItemVerifyCheckedIfAlive(ImGuiTestContext* self, ImGuiTestRef_c ref, bool checked) {
    return self->ItemVerifyCheckedIfAlive(ConvertToCPP_ImGuiTestRef(ref), checked);
}

CIMGUI_API void ImGuiTestContext_ItemHold(ImGuiTestContext* self, ImGuiTestRef_c ref, float time) {
    return self->ItemHold(ConvertToCPP_ImGuiTestRef(ref), time);
}

CIMGUI_API void ImGuiTestContext_ItemHoldForFrames(ImGuiTestContext* self, ImGuiTestRef_c ref, int frames) {
    return self->ItemHoldForFrames(ConvertToCPP_ImGuiTestRef(ref), frames);
}

CIMGUI_API void
ImGuiTestContext_ItemDragOverAndHold(ImGuiTestContext* self, ImGuiTestRef_c ref_src, ImGuiTestRef_c ref_dst) {
    return self->ItemDragOverAndHold(ConvertToCPP_ImGuiTestRef(ref_src), ConvertToCPP_ImGuiTestRef(ref_dst));
}

CIMGUI_API void ImGuiTestContext_ItemDragAndDrop(
    ImGuiTestContext* self,
    ImGuiTestRef_c ref_src,
    ImGuiTestRef_c ref_dst,
    ImGuiMouseButton button
) {
    return self->ItemDragAndDrop(ConvertToCPP_ImGuiTestRef(ref_src), ConvertToCPP_ImGuiTestRef(ref_dst), button);
}

CIMGUI_API void ImGuiTestContext_ItemDragToPos(ImGuiTestContext* self, ImGuiTestRef_c ref_src, ImVec2_c pos) {
    return self->ItemDragToPos(ConvertToCPP_ImGuiTestRef(ref_src), ConvertToCPP_ImVec2(pos));
}

CIMGUI_API void ImGuiTestContext_ItemDragWithDelta(ImGuiTestContext* self, ImGuiTestRef_c ref_src, ImVec2_c pos_delta) {
    return self->ItemDragWithDelta(ConvertToCPP_ImGuiTestRef(ref_src), ConvertToCPP_ImVec2(pos_delta));
}

CIMGUI_API void ImGuiTestContext_TabClose(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->TabClose(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API bool
ImGuiTestContext_TabBarCompareOrder(ImGuiTestContext* self, ImGuiTabBar* tab_bar, const char** tab_order) {
    return self->TabBarCompareOrder(tab_bar, tab_order);
}

CIMGUI_API void ImGuiTestContext_MenuAction(ImGuiTestContext* self, ImGuiTestAction action, ImGuiTestRef_c ref) {
    return self->MenuAction(action, ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void
ImGuiTestContext_MenuActionAll(ImGuiTestContext* self, ImGuiTestAction action, ImGuiTestRef_c ref_parent) {
    return self->MenuActionAll(action, ConvertToCPP_ImGuiTestRef(ref_parent));
}

CIMGUI_API void ImGuiTestContext_MenuClick(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->MenuClick(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_MenuCheck(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->MenuCheck(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_MenuUncheck(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->MenuUncheck(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_MenuCheckAll(ImGuiTestContext* self, ImGuiTestRef_c ref_parent) {
    return self->MenuCheckAll(ConvertToCPP_ImGuiTestRef(ref_parent));
}

CIMGUI_API void ImGuiTestContext_MenuUncheckAll(ImGuiTestContext* self, ImGuiTestRef_c ref_parent) {
    return self->MenuUncheckAll(ConvertToCPP_ImGuiTestRef(ref_parent));
}

CIMGUI_API void ImGuiTestContext_ComboClick(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ComboClick(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_ComboClickAll(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->ComboClickAll(ConvertToCPP_ImGuiTestRef(ref));
}

CIMGUI_API void ImGuiTestContext_TableOpenContextMenu(ImGuiTestContext* self, ImGuiTestRef_c ref, int column_n) {
    return self->TableOpenContextMenu(ConvertToCPP_ImGuiTestRef(ref), column_n);
}

CIMGUI_API ImGuiSortDirection ImGuiTestContext_TableClickHeader(
    ImGuiTestContext* self,
    ImGuiTestRef_c ref,
    const char* label,
    ImGuiKeyChord key_mods
) {
    return self->TableClickHeader(ConvertToCPP_ImGuiTestRef(ref), label, key_mods);
}

CIMGUI_API void
ImGuiTestContext_TableSetColumnEnabled(ImGuiTestContext* self, ImGuiTestRef_c ref, const char* label, bool enabled) {
    return self->TableSetColumnEnabled(ConvertToCPP_ImGuiTestRef(ref), label, enabled);
}

CIMGUI_API void
ImGuiTestContext_TableSetColumnEnabled2(ImGuiTestContext* self, ImGuiTestRef_c ref, int column_n, bool enabled) {
    return self->TableSetColumnEnabled(ConvertToCPP_ImGuiTestRef(ref), column_n, enabled);
}

CIMGUI_API void
ImGuiTestContext_TableResizeColumn(ImGuiTestContext* self, ImGuiTestRef_c ref, int column_n, float width) {
    return self->TableResizeColumn(ConvertToCPP_ImGuiTestRef(ref), column_n, width);
}

CIMGUI_API void
ImGuiTestContext_TableResizeColumn2(ImGuiTestContext* self, ImGuiTestRef_c ref, const char* label, float width) {
    return self->TableResizeColumn(ConvertToCPP_ImGuiTestRef(ref), label, width);
}

CIMGUI_API const ImGuiTableSortSpecs* ImGuiTestContext_TableGetSortSpecs(ImGuiTestContext* self, ImGuiTestRef_c ref) {
    return self->TableGetSortSpecs(ConvertToCPP_ImGuiTestRef(ref));
}

#ifdef IMGUI_HAS_VIEWPORT

CIMGUI_API void
ImGuiTestContext_ViewportPlatform_SetWindowPos(ImGuiTestContext* self, ImGuiViewport* viewport, const ImVec2* pos) {
    return self->ViewportPlatform_SetWindowPos(viewport, *pos);
}

CIMGUI_API void
ImGuiTestContext_ViewportPlatform_SetWindowSize(ImGuiTestContext* self, ImGuiViewport* viewport, const ImVec2* size) {
    return self->ViewportPlatform_SetWindowSize(viewport, *size);
}

CIMGUI_API void ImGuiTestContext_ViewportPlatform_SetWindowFocus(ImGuiTestContext* self, ImGuiViewport* viewport) {
    return self->ViewportPlatform_SetWindowFocus(viewport);
}

CIMGUI_API void ImGuiTestContext_ViewportPlatform_CloseWindow(ImGuiTestContext* self, ImGuiViewport* viewport) {
    return self->ViewportPlatform_CloseWindow(viewport);
}

#endif  // IMGUI_HAS_VIEWPORT

#ifdef IMGUI_HAS_DOCK

CIMGUI_API void ImGuiTestContext_DockClear(ImGuiTestContext* self, const char* window_name) {
    return self->DockClear(window_name, nullptr);  // DockClear takes a null terminated list of window names.
}
CIMGUI_API void ImGuiTestContext_DockInto(
    ImGuiTestContext* self,
    ImGuiTestRef_c src_id,
    ImGuiTestRef_c dst_id,
    ImGuiDir split_dir,
    bool is_outer_docking,
    ImGuiTestOpFlags flags
) {
    return self->DockInto(
        ConvertToCPP_ImGuiTestRef(src_id),
        ConvertToCPP_ImGuiTestRef(dst_id),
        split_dir,
        is_outer_docking,
        flags
    );
}
CIMGUI_API void ImGuiTestContext_UndockNode(ImGuiTestContext* self, ImGuiID dock_id) {
    return self->UndockNode(dock_id);
}
CIMGUI_API void ImGuiTestContext_UndockWindow(ImGuiTestContext* self, const char* window_name) {
    return self->UndockWindow(window_name);
}
CIMGUI_API bool ImGuiTestContext_WindowIsUndockedOrStandalone(ImGuiTestContext* self, ImGuiWindow* window) {
    return self->WindowIsUndockedOrStandalone(window);
}
CIMGUI_API bool ImGuiTestContext_DockIdIsUndockedOrStandalone(ImGuiTestContext* self, ImGuiID dock_id) {
    return self->DockIdIsUndockedOrStandalone(dock_id);
}
CIMGUI_API void ImGuiTestContext_DockNodeHideTabBar(ImGuiTestContext* self, ImGuiDockNode* node, bool hidden) {
    return self->DockNodeHideTabBar(node, hidden);
}

#endif  // IMGUI_HAS_DOCK

CIMGUI_API void ImGuiTestContext_PerfCalcRef(ImGuiTestContext* self) { return self->PerfCalcRef(); }

CIMGUI_API void ImGuiTestContext_PerfCapture(
    ImGuiTestContext* self,
    const char* category,
    const char* test_name,
    const char* csv_file
) {
    return self->PerfCapture(category, test_name, csv_file);
}

// Custom functions:

CIMGUI_API void teClearUiState() {
    ImGuiContext& context = *ImGui::GetCurrentContext();
    for (ImGuiWindow* window : context.Windows) {
        window->StateStorage.Clear();
    }
}

CIMGUI_API float ImGuiTestContext_GetScrollX(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->GetWindowByRef(ConvertToCPP_ImGuiTestRef(window_ref))->Scroll.x;
}

CIMGUI_API float ImGuiTestContext_GetScrollY(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->GetWindowByRef(ConvertToCPP_ImGuiTestRef(window_ref))->Scroll.y;
}

CIMGUI_API float ImGuiTestContext_GetScrollMaxX(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->GetWindowByRef(ConvertToCPP_ImGuiTestRef(window_ref))->ScrollMax.x;
}

CIMGUI_API float ImGuiTestContext_GetScrollMaxY(ImGuiTestContext* self, ImGuiTestRef_c window_ref) {
    return self->GetWindowByRef(ConvertToCPP_ImGuiTestRef(window_ref))->ScrollMax.y;
}
