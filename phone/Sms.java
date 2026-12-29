import android.os.IBinder;
import java.lang.reflect.Method;

/**
 * Hands a raw SMS to Android's own SMS service, which then treats it like one
 * from the network. The emulator's modem can't deliver named senders such as
 * VM-HDFCBK-S. Runs as root on an emulated phone only, see phone/check.py.
 */
public class Sms {
    public static void main(String[] args) throws Exception {
        byte[] pdu = new byte[args[0].length() / 2];
        for (int i = 0; i < pdu.length; i++) {
            pdu[i] = (byte) Integer.parseInt(args[0].substring(2 * i, 2 * i + 2), 16);
        }
        IBinder binder = (IBinder) Class.forName("android.os.ServiceManager")
            .getMethod("getService", String.class)
            .invoke(null, "isms");
        Object service = Class.forName("com.android.internal.telephony.ISms$Stub")
            .getMethod("asInterface", IBinder.class)
            .invoke(null, binder);
        int sim = (int) Class.forName("android.telephony.SubscriptionManager")
            .getMethod("getDefaultSmsSubscriptionId")
            .invoke(null);
        for (Method method : service.getClass().getMethods()) {
            if (method.getName().equals("injectSmsPduForSubscriber")) {
                method.invoke(service, sim, pdu, "3gpp", null);
                System.out.println("handed over for SIM " + sim);
                return;
            }
        }
        System.out.println("this Android has no injectSmsPduForSubscriber");
    }
}
