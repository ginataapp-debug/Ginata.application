package ke.co.ginata.admin;

import android.app.*;
import android.content.*;
import android.graphics.Color;
import android.net.Uri;
import android.net.http.SslError;
import android.os.*;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;
import org.json.JSONTokener;

/** A single, trusted console. No JavaScript bridge or stored login. Google returns only a PKCE code. */
public final class AdminActivity extends Activity {
    private static final String SITE="https://ginata.co.ke", HOME=SITE+"/admin/";
    private static final int SAVE=41;
    private WebView web;
    private LinearLayout message;
    private TextView title;
    private Button retry;
    private String exportUrl;
    private long stopped;
    private boolean failed;
    private boolean waitingForGoogle;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        FrameLayout frame=new FrameLayout(this);
        frame.setBackgroundColor(Color.rgb(9,59,50));
        if (Build.VERSION.SDK_INT>=30) {
            getWindow().setDecorFitsSystemWindows(false);
            frame.setOnApplyWindowInsetsListener((v,insets)->{
                android.graphics.Insets bars=insets.getInsets(WindowInsets.Type.systemBars()
                    |WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
                v.setPadding(bars.left,bars.top,bars.right,bars.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        web=new WebView(this);
        WebView.setWebContentsDebuggingEnabled(false);
        WebSettings s=web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setDomStorageEnabled(false);
        s.setCacheMode(WebSettings.LOAD_NO_CACHE);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        s.setSaveFormData(false);
        CookieManager.getInstance().setAcceptCookie(false);
        web.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){
                if(!r.isForMainFrame())return true;
                String target=r.getUrl().toString();
                if(HOME.equals(target))return false;
                if(HOME.equals(v.getUrl()) && target.matches("ginata-theme://select/(highlands|sage|boutique|noir)")){
                    getPreferences(MODE_PRIVATE).edit().putString("theme", r.getUrl().getLastPathSegment()).apply();
                    return true;
                }
                if(HOME.equals(v.getUrl()) && target.startsWith(HOME+"google/#")
                    && target.substring((HOME+"google/#").length()).matches("[A-Za-z0-9_-]{43}[.][A-Za-z0-9_-]{32}")){
                    waitingForGoogle=true;
                    try{
                        Intent browser=new Intent(Intent.ACTION_VIEW,r.getUrl());
                        browser.addCategory(Intent.CATEGORY_BROWSABLE);
                        startActivity(browser);
                    }catch(ActivityNotFoundException ex){
                        waitingForGoogle=false;
                        toast("Open Google sign-in with a web browser.");
                    }
                }
                return true;
            }
            @Override public void onReceivedSslError(WebView v,SslErrorHandler handler,SslError error){
                handler.cancel();
                if(HOME.equals(error.getUrl()))error();
            }
            @Override public void onReceivedError(WebView v,WebResourceRequest r,WebResourceError e){
                if(r.isForMainFrame()||String.valueOf(r.getUrl().getPath()).endsWith(".js"))error();
            }
            @Override public void onReceivedHttpError(WebView v,WebResourceRequest r,WebResourceResponse e){
                if(r.isForMainFrame())error();
            }
            @Override public void onPageFinished(WebView v,String url){
                if(!HOME.equals(url)){error();return;}
                // A native WebView cannot download blob URLs. Keep only the latest
                // report in the document, never fetch it through a privileged bridge.
                v.evaluateJavascript("(()=>{window.ginataAndroid=true;window.ginataNativeTheme=true;"
                    +"if(typeof applyAppearance==='function')applyAppearance("+JSONObject.quote(getPreferences(MODE_PRIVATE).getString("theme","highlands"))+");"
                    +"if(!document.querySelector('#login, .workspace'))return false;"
                    +"if(!window.ginataReport){const create=URL.createObjectURL.bind(URL);"
                    +"URL.createObjectURL=b=>{const u=create(b);if(b.type.startsWith('text/csv')){"
                    +"const item={url:u};window.ginataReport=item;"
                    +"b.text().then(text=>item.text=text);"
                    +"setTimeout(()=>{if(window.ginataReport===item)window.ginataReport=null},60000);}"
                    +"return u}}return true})()",result->{
                    if(failed || !"true".equals(result))error();
                    else message.setVisibility(View.GONE);
                });
            }
        });
        web.setDownloadListener((url,ua,cd,type,size)->{
            if(exportUrl!=null || !HOME.equals(web.getUrl()) || !url.startsWith("blob:"+SITE+"/")
                    || type==null || !type.startsWith("text/csv")){toast("Export unavailable.");return;}
            exportUrl=url;
            try {
                startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE).setType("text/csv")
                    .putExtra(Intent.EXTRA_TITLE,"Ginata-report.csv"), SAVE);
            }catch(ActivityNotFoundException e){exportUrl=null;toast("No document picker available.");}
        });
        frame.addView(web);
        message=new LinearLayout(this);
        message.setBackgroundColor(Color.rgb(9,59,50));
        message.setGravity(Gravity.CENTER);
        message.setOrientation(LinearLayout.VERTICAL);
        ImageView mark=new ImageView(this);
        mark.setImageDrawable(getApplicationInfo().loadIcon(getPackageManager()));
        int size=(int)(86*getResources().getDisplayMetrics().density);
        message.addView(mark,size,size);
        title=new TextView(this);
        title.setTextSize(21);
        title.setTextColor(Color.WHITE);
        title.setGravity(Gravity.CENTER);
        message.addView(title);
        retry=new Button(this);
        retry.setText("Try again");
        retry.setOnClickListener(v->open());
        message.addView(retry);
        frame.addView(message);
        setContentView(frame);
        if(Build.VERSION.SDK_INT>=33)getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
            android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT,this::back);
        open();
    }
    @Override protected void onNewIntent(Intent intent){
        super.onNewIntent(intent);
        Uri data=intent.getData();
        if(!waitingForGoogle || !Intent.ACTION_VIEW.equals(intent.getAction()) || data==null
                || !data.isHierarchical() || !"ginataadmin".equals(data.getScheme())
                || !"signin".equals(data.getAuthority()) || !HOME.equals(web.getUrl()))return;
        String state=data.getQueryParameter("state"), code=data.getQueryParameter("code");
        if(state==null || !state.matches("[A-Za-z0-9_-]{32}") || code==null
                || !code.matches("[A-Za-z0-9_.-]{1,2048}"))return;
        web.evaluateJavascript("finishAndroidLogin("+JSONObject.quote(state)+","+JSONObject.quote(code)+")",null);
    }
    private void open(){
        waitingForGoogle=false;
        failed=false;
        exportUrl=null;
        title.setText("Ginata Admin");
        retry.setVisibility(View.GONE);
        message.setVisibility(View.VISIBLE);
        web.loadUrl(HOME);
    }
    private void error(){
        failed=true;
        title.setText("Can’t load Ginata Admin");
        retry.setVisibility(View.VISIBLE);
        message.setVisibility(View.VISIBLE);
    }
    private void toast(String text){Toast.makeText(this,text,Toast.LENGTH_LONG).show();}
    @Override protected void onActivityResult(int request,int code,Intent result){
        super.onActivityResult(request,code,result);
        if(request!=SAVE)return;
        String url=exportUrl;
        exportUrl=null;
        if(code!=RESULT_OK || result==null || result.getData()==null)return;
        Uri uri=result.getData();
        if(url==null || !HOME.equals(web.getUrl()) || !"content".equals(uri.getScheme())){
            toast("Export expired. Please try again.");return;
        }
        // Only read a same-origin CSV chosen through the system document picker.
        web.evaluateJavascript("(()=>{const item=window.ginataReport;window.ginataReport=null;"
            +"return document.querySelector('.workspace') && item && item.url==="+JSONObject.quote(url)+
            " ? item.text : null})()",value->{
            if(value==null||value.equals("null")){toast("Export expired. Please try again.");return;}
            new Thread(()->{
                try{
                    Object data=new JSONTokener(value).nextValue();
                    if(!(data instanceof String))throw new IllegalArgumentException();
                    try(OutputStream out=getContentResolver().openOutputStream(uri,"wt")){
                        out.write(((String)data).getBytes(StandardCharsets.UTF_8));
                    }
                    runOnUiThread(()->toast("Report saved."));
                }catch(Exception ex){runOnUiThread(()->toast("Report could not be saved."));}
            }).start();
        });
    }
    private void back(){
        web.evaluateJavascript("(()=>{const d=document.querySelector('dialog[open]');if(d){closePanel();return true;}return false})()",handled->{
            if(!"true".equals(handled))finish();
        });
    }
    @Override public void onBackPressed(){back();}
    @Override protected void onStop(){stopped=SystemClock.elapsedRealtime();super.onStop();}
    @Override protected void onResume(){
        super.onResume();
        if(stopped>0 && SystemClock.elapsedRealtime()-stopped>=900000)open();
        stopped=0;
    }
    @Override protected void onDestroy(){
        web.stopLoading();
        ((ViewGroup)web.getParent()).removeView(web);
        web.destroy();
        super.onDestroy();
    }
}
