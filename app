import pandas as pd
import matplotlib.pyplot as plt
from matplotlib.ticker import MaxNLocator, AutoMinorLocator
import os
import streamlit as st

# --- Globální proměnné ---
graph_defs = []
current_graph = 0
color_map = {}
custom_limits = {}
custom_x_limits = None
last_figures = []
current_df = None
use_filtered_range = True

# --- Složka pro ukládání grafů ---
save_folder = os.path.join(os.path.expanduser("~"), "Desktop", "Grafy")
os.makedirs(save_folder, exist_ok=True)

# --- Pomocné funkce ---
def distinct_colors(n):
    import colorsys
    colors = []
    for i in range(n):
        h = i / max(1, n)
        s = 0.9
        l = 0.5
        r, g, b = colorsys.hls_to_rgb(h, l, s)
        colors.append((r, g, b))
    return colors

# --- Generování grafů ---
def generate_graphs(df, graphs, x_choice, selected_graphs=None, date_from=None, date_to=None):
    global last_figures, current_df, color_map
    local_df_full = df.copy()
    last_figures = []

    # Připravíme barvy pro všechny veličiny
    all_sensors = []
    for _, y_choices in graphs:
        all_sensors.extend([col[0] for col in y_choices])
    unique_sensors = list(set(all_sensors))
    palette = distinct_colors(len(unique_sensors))
    for i, sensor in enumerate(unique_sensors):
        if sensor not in color_map:
            color_map[sensor] = palette[i]

    for idx_g, (graph_name, y_choices) in enumerate(graphs):
        if selected_graphs and graph_name not in selected_graphs:
            continue

        x_col = x_choice
        x_raw = local_df_full[x_col]
        x_dt = pd.to_datetime(x_raw, errors="coerce")
        x_is_dt = x_dt.notna().sum() > 0
        local_df_full['_x_plot'] = x_dt if x_is_dt else pd.to_numeric(x_raw, errors='coerce')
        local_df = local_df_full.copy()

        if date_from and x_is_dt:
            local_df = local_df[local_df['_x_plot'] >= date_from]
        if date_to and x_is_dt:
            local_df = local_df[local_df['_x_plot'] <= date_to]

        if custom_x_limits is not None:
            try:
                if x_is_dt:
                    xmin, xmax = pd.to_datetime(custom_x_limits[0]), pd.to_datetime(custom_x_limits[1])
                else:
                    xmin, xmax = float(custom_x_limits[0]), float(custom_x_limits[1])
                local_df = local_df[(local_df['_x_plot'] >= xmin) & (local_df['_x_plot'] <= xmax)]
            except:
                pass

        current_df = local_df.copy()
        fig, host = plt.subplots(figsize=(16,6))
        fig.patch.set_facecolor("white")
        host.set_facecolor("white")
        lines, unit_axes, offset = [], {}, 1

        # --- Kreslení křivek ---
        for idx, col in enumerate(y_choices):
            sensor, text, unit = col
            if unit in unit_axes:
                ax = unit_axes[unit]
            else:
                ax = host if not unit_axes else host.twinx()
                if unit_axes:
                    ax.spines["right"].set_position(("axes", 1 + 0.1 * offset))
                    offset += 1
                ax.set_ylabel(unit)
                ax.set_facecolor("white")
                ax.patch.set_alpha(0)
                unit_axes[unit] = ax

            y_numeric = pd.to_numeric(local_df[col], errors="coerce")
            color = color_map[sensor]
            legend_label = f"{sensor} [{unit}]"
            l, = ax.plot(local_df['_x_plot'], y_numeric, color=color, label=legend_label)
            lines.append(l)
            if col in custom_limits:
                ax.set_ylim(custom_limits[col])

        # --- Formátování os ---
        for ax in unit_axes.values():
            ax.yaxis.set_major_locator(MaxNLocator(nbins=10, integer=False))
            ax.yaxis.set_minor_locator(AutoMinorLocator(2))

        if custom_x_limits is not None:
            try:
                if x_is_dt:
                    host.set_xlim(pd.to_datetime(custom_x_limits[0]), pd.to_datetime(custom_x_limits[1]))
                else:
                    host.set_xlim(float(custom_x_limits[0]), float(custom_x_limits[1]))
            except:
                pass

        host.set_xlabel(f"{x_col[0]} | {x_col[1]} | {x_col[2]}")

        # --- xticks ---
        if x_is_dt:
            if len(local_df) > 0:
                xticks = local_df['_x_plot'][::max(1, len(local_df) // 15)]
                host.set_xticks(xticks)
                time_span_days = (local_df['_x_plot'].max() - local_df['_x_plot'].min()).total_seconds()/86400
                if time_span_days < 5:
                    host.set_xticklabels(xticks.dt.strftime("%Y-%m-%d %H"))
                else:
                    host.set_xticklabels(xticks.dt.strftime("%Y-%m-%d"))
            else:
                host.set_xticklabels([])
        else:
            if len(local_df) > 0:
                xticks = local_df['_x_plot'][::max(1, len(local_df) // 15)]
                host.set_xticks(xticks)
                host.set_xticklabels([str(x) for x in xticks])
            else:
                host.set_xticklabels([])

        for tick in host.get_xticklabels():
            tick.set_rotation(45)
            tick.set_ha("right")

        host.grid(True, which="both", axis="both")
        host.legend(lines, [l.get_label() for l in lines], loc="upper left", bbox_to_anchor=(-0.3, 1.01))
        plt.title(graph_name)
        plt.tight_layout()

        # --- Uložení a zobrazení ---
        fname = os.path.join(save_folder, f"{graph_name}.png")
        fig.savefig(fname)
        st.pyplot(fig)
        last_figures.append(fig)


# ==============================
# STREAMLIT APP
# ==============================

st.title("📊 Generátor grafů z Excelu")

# Nahrání Excelu
st.sidebar.header("Data")
uploaded = st.sidebar.file_uploader("Nahraj svůj Excel soubor (.xlsx)", type=["xlsx"])

if uploaded is not None:
    try:
        df = pd.read_excel(uploaded, header=[0,1,2])
        st.sidebar.success("Soubor byl úspěšně načten.")
    except Exception as e:
        st.sidebar.error(f"Chyba při načítání souboru: {e}")
        st.stop()
else:
    st.info("Nahraj Excel soubor vlevo v panelu.")
    st.stop()

# Výběr osy X
x_choice = st.sidebar.selectbox("Vyber osu X", df.columns.tolist())

# Výběr os Y
y_choices = st.sidebar.multiselect("Vyber osy Y", df.columns.tolist())

# Filtrování podle data
date_from = st.sidebar.date_input("Datum od", None)
date_to = st.sidebar.date_input("Datum do", None)

if st.sidebar.button("Generovat graf"):
    if not y_choices:
        st.warning("Vyber aspoň jednu osu Y.")
    else:
        generate_graphs(df, [("Graf", y_choices)], x_choice, date_from=date_from, date_to=date_to)
