.class public Lcom/haydaymod/Watchdog;
.super Ljava/lang/Thread;

# [haydaymod] ANR diagnosis: background thread that dumps every thread's Java stack
# (name + state + frames) into logcat under tag "haydaymod" at T+8s and T+14s,
# i.e. while the main thread is blocked but before system_server kills the process (~T+16s).
# The dump is built as ONE string and emitted in <=3500-char chunks (logd payload limit),
# so per-line rate limiting / DoS backpressure cannot drop frames.
#
# REGISTER SEMANTICS (verified empirically with this smali build):
#   .registers N = TOTAL register count INCLUDING parameters/this.
#   Locals occupy [0, N-ins); p0..p(ins-1) occupy the last `ins` slots.

# direct methods
.method constructor <init>()V
    # ins=1 (this only), no locals needed -> total 1
    .registers 1

    invoke-direct {p0}, Ljava/lang/Thread;-><init>()V

    return-void
.end method

.method public static start()V
    # static, ins=0, one local v0 -> total 1
    .registers 1

    new-instance v0, Lcom/haydaymod/Watchdog;

    invoke-direct {v0}, Lcom/haydaymod/Watchdog;-><init>()V

    invoke-virtual {v0}, Ljava/lang/Thread;->start()V

    return-void
.end method


# virtual methods
.method public run()V
    # ins=1 (this); locals: v0,v1 = wide sleep ms, v2 = label string -> total 4
    .registers 4

    :try_start_0
    const-wide/16 v0, 0x1f40    # 8000 ms -> T+8s dump (wide pair v0,v1)

    invoke-static {v0, v1}, Ljava/lang/Thread;->sleep(J)V

    const-string v2, "T+8S"     # separate reg: never clobber a live wide half

    invoke-direct {p0, v2}, Lcom/haydaymod/Watchdog;->dumpAll(Ljava/lang/String;)V

    const-wide/16 v0, 0x1770    # +6000 ms -> T+14s dump (state-change check)

    invoke-static {v0, v1}, Ljava/lang/Thread;->sleep(J)V

    const-string v2, "T+14S"

    invoke-direct {p0, v2}, Lcom/haydaymod/Watchdog;->dumpAll(Ljava/lang/String;)V
    :try_end_0
    .catch Ljava/lang/Exception; {:try_start_0 .. :try_end_0} :catch_0

    :catch_0
    return-void
.end method

.method private dumpAll(Ljava/lang/String;)V
    # ins=2 (this + label); locals v0..v9 -> total 12
    .registers 12

    # ---- build the whole dump into one StringBuilder ----
    new-instance v0, Ljava/lang/StringBuilder;

    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V

    const-string v1, "=== THREAD DUMP "

    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v0, p1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    const-string v1, " ==="

    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    # iterate all live threads
    invoke-static {}, Ljava/lang/Thread;->getAllStackTraces()Ljava/util/Map;

    move-result-object v2

    invoke-interface {v2}, Ljava/util/Map;->keySet()Ljava/util/Set;

    move-result-object v2

    invoke-interface {v2}, Ljava/util/Set;->iterator()Ljava/util/Iterator;

    move-result-object v2

    :loop
    invoke-interface {v2}, Ljava/util/Iterator;->hasNext()Z

    move-result v3

    if-eqz v3, :done

    invoke-interface {v2}, Ljava/util/Iterator;->next()Ljava/lang/Object;

    move-result-object v3

    check-cast v3, Ljava/lang/Thread;

    # thread header: name + state
    const-string v4, "\nTHREAD "

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v3}, Ljava/lang/Thread;->getName()Ljava/lang/String;

    move-result-object v4

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    const-string v4, " state="

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v3}, Ljava/lang/Thread;->getState()Ljava/lang/Thread$State;

    move-result-object v4

    invoke-virtual {v4}, Ljava/lang/Object;->toString()Ljava/lang/String;

    move-result-object v4

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    # frames (capped at 40 per thread)
    invoke-virtual {v3}, Ljava/lang/Thread;->getStackTrace()[Ljava/lang/StackTraceElement;

    move-result-object v5

    array-length v6, v5

    const/16 v7, 0x28        # cap = 40

    if-lt v6, v7, :use_len
    move v6, v7
    :use_len

    const/4 v8, 0x0

    :frame_loop
    if-ge v8, v6, :next_thread

    aget-object v9, v5, v8

    const-string v4, "\n    at "

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v9}, Ljava/lang/Object;->toString()Ljava/lang/String;

    move-result-object v4

    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    add-int/lit8 v8, v8, 0x1

    goto :frame_loop

    :next_thread
    goto :loop

    :done
    # ---- emit as <=3500-char chunks (logd LOGGER_ENTRY_MAX_PAYLOAD safety) ----
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v0

    invoke-virtual {v0}, Ljava/lang/String;->length()I

    move-result v2

    const/4 v1, 0x0           # pos = 0

    :chunk_loop
    if-ge v1, v2, :emit_done

    const/16 v3, 0xdaC       # chunk size 3500
    add-int v4, v1, v3       # end candidate
    if-lt v4, v2, :in_range
    move v4, v2              # clamp to length
    :in_range

    invoke-virtual {v0, v1, v4}, Ljava/lang/String;->substring(II)Ljava/lang/String;

    move-result-object v5

    const-string v6, "haydaymod"

    invoke-static {v6, v5}, Landroid/util/Log;->e(Ljava/lang/String;Ljava/lang/String;)I

    move v1, v4

    goto :chunk_loop

    :emit_done
    return-void
.end method
